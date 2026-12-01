#!/usr/bin/env python3
"""Read coding-agent limits and emit only display data for Nonchalant Shell."""
import json
import math
import os
import selectors
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import suppress
from datetime import datetime
from hashlib import sha256
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlsplit, urlunsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener


MAX_REPLY = 1024 * 1024
REFRESH_SECONDS = 300
CLI_ENV = {**os.environ, "NO_COLOR": "1", "BROWSER": "false"}


class Unavailable(Exception):
    pass


def deadline_elapsed(_signal, _frame):
    raise TimeoutError


def terminated(_signal, _frame):
    raise SystemExit(0)


def number(value):
    if type(value) in (int, float) and math.isfinite(value):
        return value
    return None


def reset_time(value):
    try:
        if isinstance(value, str):
            try:
                value = float(value)
            except ValueError:
                parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
                return parsed.timestamp() if parsed.tzinfo else 0
        if number(value) is not None and 253402300800 <= value < 253402300800000:
            value /= 1000
        return value if number(value) is not None and 0 < value < 253402300800 else 0
    except (ValueError, OverflowError):
        return 0


def window(label, used, resets=None, group=""):
    if number(used) is None:
        return None
    row = {"label": label, "used": min(100, max(0, used)), "reset": reset_time(resets)}
    if group:
        row["group"] = group
    return row


def snapshot(rows, updated=None):
    rows = [row for row in rows if row is not None]
    if not rows:
        raise Unavailable("No limits reported for this account.")
    return {"rows": rows, "updated": updated if updated is not None else time.time()}


def output_blocks(pipe, timeout):
    with selectors.DefaultSelector() as selector:
        selector.register(pipe, selectors.EVENT_READ)
        deadline = time.monotonic() + timeout
        received = 0
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not selector.select(remaining):
                raise Unavailable("Usage request timed out.")
            block = os.read(pipe.fileno(), 65536)
            if not block:
                return
            received += len(block)
            if received > MAX_REPLY:
                raise Unavailable("CLI usage response exceeded the size limit.")
            yield block


def stop_child(child):
    if child.stdin:
        with suppress(OSError):
            child.stdin.close()
    try:
        child.wait(timeout=0.5)
    except subprocess.TimeoutExpired:
        with suppress(ProcessLookupError):
            os.killpg(child.pid, signal.SIGKILL)


def rpc(command, initialize, method, initialized=False):
    """Make one read-only request without starting an agent session."""
    with tempfile.TemporaryDirectory(prefix="nonchalant-usage-") as workdir:
        with subprocess.Popen(
            command, cwd=workdir, env=CLI_ENV, stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True,
        ) as child:
            buffer = bytearray()
            blocks = output_blocks(child.stdout, 12)

            def send(method_name, params, request_id=None):
                message = {"jsonrpc": "2.0", "method": method_name, "params": params}
                if request_id is not None:
                    message["id"] = request_id
                child.stdin.write(json.dumps(message).encode() + b"\n")
                child.stdin.flush()

            def read(request_id):
                while True:
                    while (end := buffer.find(b"\n")) != -1:
                        line = buffer[:end]
                        del buffer[:end + 1]
                        try:
                            message = json.loads(line)
                        except ValueError:
                            continue
                        if not isinstance(message, dict) or message.get("id") != request_id:
                            continue
                        result = message.get("result")
                        if not isinstance(result, dict):
                            error = message.get("error") or {}
                            if error.get("code") == -32601:
                                raise Unavailable("This CLI version does not expose usage.")
                            if "chatgpt authentication required" in str(error.get("message", "")).lower():
                                raise Unavailable("Codex needs a ChatGPT sign-in to read subscription limits.")
                            raise Unavailable("Usage request failed. Check the CLI sign-in.")
                        return result
                    block = next(blocks, None)
                    if block is None:
                        raise Unavailable("No usable response from the CLI.")
                    buffer.extend(block)

            try:
                send("initialize", initialize, 1)
                read(1)
                if initialized:
                    send("initialized", {})
                send(method, {}, 2)
                return read(2)
            finally:
                blocks.close()
                stop_child(child)


def codex():
    result = rpc(
        ["codex", "app-server", "--listen", "stdio://"],
        {"clientInfo": {"name": "nonchalant_usage", "version": "1"}},
        "account/rateLimits/read", initialized=True,
    )
    limits = result.get("rateLimitsByLimitId") or {"codex": result.get("rateLimits")}
    rows = []
    for limit_id, limit in limits.items():
        if not isinstance(limit, dict):
            continue
        name = "" if limit_id == "codex" else limit.get("limitName") or limit_id
        for key, fallback in (("primary", "Primary window"), ("secondary", "Secondary window")):
            item = limit.get(key) or {}
            minutes = number(item.get("windowDurationMins"))
            label = {300: "5 hours", 10080: "7 days"}.get(minutes)
            rows.append(window(label or (f"{minutes} min" if minutes else fallback),
                               item.get("usedPercent"), item.get("resetsAt"), name))
    return snapshot(rows)


def grok():
    result = rpc(
        ["grok", "agent", "stdio"],
        {"protocolVersion": 1, "clientCapabilities": {}},
        "_x.ai/billing",
    )
    config = result.get("config") or {}
    period = config.get("currentPeriod") or {}
    label = {"USAGE_PERIOD_TYPE_WEEKLY": "Weekly credits",
             "USAGE_PERIOD_TYPE_MONTHLY": "Monthly credits"}.get(period.get("type"), "Credits")
    used = config.get("creditUsagePercent")
    resets = period.get("end") or config.get("billingPeriodEnd")
    if number(used) is None:
        cap = number((result.get("monthlyLimit") or {}).get("val"))
        charged = number(((result.get("usage") or {}).get("totalUsed") or {}).get("val"))
        if cap and charged is not None:
            used = 100 * charged / cap
            resets = (result.get("billingCycle") or {}).get("billingPeriodEnd")
    return snapshot([window(label, used, resets)])


def antigravity():
    with tempfile.TemporaryDirectory(prefix="nonchalant-usage-") as workdir:
        with subprocess.Popen(
            ["agy", "--mode", "plan", "--print-timeout", "12s", "--print=/usage",
             "--output-format", "json"],
            cwd=workdir, env=CLI_ENV, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, start_new_session=True,
        ) as child:
            try:
                output = b"".join(output_blocks(child.stdout, 16))
                exit_code = child.wait(timeout=0.5)
            finally:
                stop_child(child)
    if exit_code:
        raise Unavailable("Antigravity usage request failed. Check agy sign-in.")
    command = json.loads(output).get("command") or {}
    if command.get("name") != "usage":
        raise Unavailable("This agy version did not return structured usage.")
    rows = []
    for group in (command.get("data") or {}).get("groups") or []:
        for bucket in group.get("buckets") or []:
            remaining = number(bucket.get("remaining_fraction"))
            if remaining is not None:
                period = bucket.get("window")
                label = {"5h": "5 hours", "weekly": "7 days"}.get(period) or bucket.get("name") or period or "Usage"
                rows.append(window(label, 100 * (1 - remaining),
                                   bucket.get("reset_time"), group.get("name")))
    return snapshot(rows)


def cache_directory():
    return Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "nonchalant"


def write_snapshot(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        try:
            json.dump(data, handle, allow_nan=False)
            handle.flush()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def claude_cache():
    return cache_directory() / "claude-usage.json"


def capture_claude():
    """Status-line hook. Persist only the documented quota fields."""
    payload = json.loads(sys.stdin.buffer.read(MAX_REPLY + 1))
    limits = payload.get("rate_limits") or {}
    rows = []
    for key, label in (("five_hour", "5 hours"), ("seven_day", "7 days")):
        item = limits.get(key) or {}
        rows.append(window(label, item.get("used_percentage"), item.get("resets_at")))
    if not any(rows):
        return
    write_snapshot(claude_cache(), snapshot(rows))


def claude():
    try:
        with claude_cache().open("rb") as handle:
            return json.loads(handle.read(MAX_REPLY + 1))
    except FileNotFoundError:
        raise Unavailable("Waiting for Claude Code status-line data. See Agent Usage settings.") from None


def proxy_base(raw):
    try:
        url = urlsplit(raw.strip())
        loopback = url.hostname in {"localhost", "127.0.0.1", "::1"}
        if (not url.hostname or url.username is not None or url.password is not None
                or url.query or url.fragment or any(char.isspace() for char in raw.strip())
                or url.port == 0 or (url.scheme != "https" and not (loopback and url.scheme == "http"))):
            raise ValueError
    except ValueError:
        raise Unavailable("Enter an HTTPS proxy base URL, or HTTP for localhost.") from None
    path = url.path.rstrip("/")
    for suffix in ("/v0/management", "/v8/management", "/v1"):
        if path.endswith(suffix):
            path = path[:-len(suffix)]
            break
    return urlunsplit((url.scheme, url.netloc, path, "", ""))


def proxy_key(action, base, key=None):
    args = ["secret-tool", action]
    if action == "store":
        args.append("--label=Nonchalant Shell CLIProxyAPI")
    reply = subprocess.run(
        [*args, "application", "nonchalant-agent-usage", "proxy", base],
        input=key or "", text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=20,
    )
    if reply.returncode:
        error = ("Save a management key in Agent Usage settings." if action == "lookup"
                 else "Could not update the key. Unlock your desktop keyring and retry.")
        raise Unavailable(error)
    return reply.stdout.rstrip("\n") if action == "lookup" else ""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def proxy_json(opener, base, key, endpoints):
    for endpoint in endpoints:
        try:
            request = Request(base + endpoint, headers={"Authorization": "Bearer " + key,
                                                        "Accept": "application/json",
                                                        "User-Agent": "NonchalantShell/1.0"})
            with opener.open(request, timeout=6) as reply:
                return json.loads(reply.read(MAX_REPLY + 1))
        except HTTPError as error:
            code = error.code
            error.close()
            if code in (404, 405):
                continue
            if code in (401, 403):
                raise Unavailable("Proxy rejected the management key or access policy.") from None
            raise Unavailable(f"Proxy returned HTTP {code}.") from None
    return None


def header_number(value):
    try:
        return number(float(value))
    except (TypeError, ValueError, OverflowError):
        return None


def proxy_observed_windows(files):
    rows = []
    accounts = {"codex": 0, "claude": 0}
    for credential in files:
        provider = str(credential.get("provider") or credential.get("type") or "").lower()
        if provider not in accounts or credential.get("disabled"):
            continue
        accounts[provider] += 1
        name = {"codex": "Codex", "claude": "Claude"}[provider]
        label = f"{name} {accounts[provider]}"
        quota = credential.get("quota") or {}
        signals = {key.lower(): value for key, value in (quota.get("signals") or {}).items()}
        observed = reset_time(quota.get("observed_at"))
        for codex_key, claude_key, duration in (("primary", "5h", "5 hours"), ("secondary", "7d", "7 days")):
            if provider == "codex":
                prefix = f"x-codex-{codex_key}-"
                used = header_number(signals.get(prefix + "used-percent"))
                resets = signals.get(prefix + "reset-at")
                minutes = header_number(signals.get(prefix + "window-minutes"))
                if minutes:
                    duration = {300: "5 hours", 10080: "7 days"}.get(minutes, f"{minutes:g} min")
            else:
                prefix = f"anthropic-ratelimit-unified-{claude_key}-"
                fraction = header_number(signals.get(prefix + "utilization"))
                used = fraction * 100 if fraction is not None else None
                resets = signals.get(prefix + "reset")
            row = window(duration, used, resets, label)
            if row:
                row["observed"] = observed
                rows.append(row)
    return rows


def proxy_fetch(base, key):
    # Only read credential metadata and usage snapshots. Reading the usage queue would consume events.
    opener = build_opener(ProxyHandler({}), NoRedirect())
    credentials = proxy_json(opener, base, key, ("/v8/management/credentials", "/v0/management/auth-files"))
    files = credentials.get("files") or credentials.get("credentials") or [] if isinstance(credentials, dict) else []
    files = [credential for credential in files if isinstance(credential, dict)]
    rows = proxy_observed_windows(files)
    if files:
        for field, label in (("success", "Successful account requests"), ("failed", "Failed account requests")):
            counters = [number(credential.get(field)) for credential in files]
            if any(count is not None for count in counters):
                rows.append({"label": label, "value": f"{sum(count or 0 for count in counters):,}"})
    if rows:
        return snapshot(rows)

    stats = proxy_json(opener, base, key, ("/v0/management/usage",))
    if stats:
        usage = stats.get("usage") or {}
        rows = [{"label": label, "value": f"{value:,}"} for label, value in
                (("Requests", usage.get("total_requests")), ("Tokens", usage.get("total_tokens")))
                if number(value) is not None]
        if rows:
            return snapshot(rows)

    stats = proxy_json(opener, base, key, ("/v8/management/observability/usage/api-keys",
                                         "/v0/management/api-key-usage"))
    if stats is not None:
        counters = [counter for keys in stats.values() if isinstance(keys, dict)
                    for counter in keys.values() if isinstance(counter, dict)]
        for field, label in (("success", "Successful API-key requests"), ("failed", "Failed API-key requests")):
            values = [number(counter.get(field)) for counter in counters]
            if any(value is not None for value in values):
                rows.append({"label": label, "value": f"{sum(value or 0 for value in values):,}"})
        if rows:
            return snapshot(rows)
    raise Unavailable("The proxy has no usage statistics or observed limits to display.")


def snapshot_path(action, base=""):
    identity = f"proxy-{sha256(base.encode()).hexdigest()}" if action == "proxy" else action
    return cache_directory() / "agent-usage" / f"{identity}.json"


def usage_result(action, fetch):
    try:
        return fetch()
    except Unavailable as error:
        return {"error": str(error)}
    except FileNotFoundError:
        names = {"agy": "agy", "codex": "codex", "grok": "grok"}
        return {"error": f"{names.get(action, 'secret-tool')} is missing from PATH."}
    except (TimeoutError, subprocess.TimeoutExpired):
        return {"error": "Usage request timed out."}
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return {"error": "Could not read usage data."}


def cached_usage(action, fetch, *, base="", fresh=False):
    path = snapshot_path(action, base)
    cached = {}
    with suppress(OSError, ValueError):
        with path.open("rb") as handle:
            data = json.loads(handle.read(MAX_REPLY + 1))
            if isinstance(data, dict):
                cached = data
    checked = number(cached.get("checked"))
    if not fresh and checked is not None and 0 <= time.time() - checked < REFRESH_SECONDS:
        return cached

    result = usage_result(action, fetch)
    if result.get("error") and isinstance(cached.get("rows"), list):
        result = {"rows": cached["rows"], "updated": cached.get("updated"), **result}
    result["checked"] = time.time()
    with suppress(OSError):
        write_snapshot(path, result)
    return result


def main():
    action = sys.argv[1]
    if action == "capture-claude":
        capture_claude()
        return
    fresh = sys.argv[-1] == "--fresh"
    if action in ("proxy", "store", "clear"):
        base = proxy_base(sys.argv[2])
        if action == "store":
            key = json.loads(sys.stdin.readline(16384))
            key = key.strip() if isinstance(key, str) else ""
            if not key:
                raise Unavailable("Enter the CLIProxyAPI management key.")
            if any(ord(char) < 32 or ord(char) == 127 for char in key):
                raise Unavailable("The management key must be on one line.")
            proxy_key("store", base, key)
            with suppress(OSError):
                snapshot_path("proxy", base).unlink(missing_ok=True)
            return {"base": base}
        if action == "clear":
            proxy_key("clear", base)
            with suppress(OSError):
                snapshot_path("proxy", base).unlink(missing_ok=True)
            return {"base": base}
        return cached_usage(action, lambda: proxy_fetch(base, proxy_key("lookup", base)), base=base, fresh=fresh)
    fetch = {"codex": codex, "grok": grok, "claude": claude, "agy": antigravity}[action]
    # Claude's status-line hook already maintains a disk snapshot.
    return fetch() if action == "claude" else cached_usage(action, fetch, fresh=fresh)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, terminated)
    signal.signal(signal.SIGALRM, deadline_elapsed)
    signal.alarm(30)
    try:
        result = usage_result(sys.argv[1], main)
    finally:
        signal.alarm(0)
    if sys.argv[1] != "capture-claude":
        print(json.dumps(result, allow_nan=False))
