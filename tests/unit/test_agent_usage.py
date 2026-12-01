import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import Mock, patch

from scripts import agent_usage


class ProxyFixture(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        self.server.requests.append((self.path, self.headers.get("Authorization")))
        status, body = self.server.routes.get(self.path, (404, {}))
        self.send_response(status)
        if status == 302:
            self.send_header("Location", self.server.url + "/other")
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())


class AgentUsageTests(unittest.TestCase):
    def test_usage_cache_reuses_results_for_five_minutes_and_preserves_last_success(self):
        with tempfile.TemporaryDirectory() as directory, \
                patch.dict(os.environ, {"XDG_CACHE_HOME": directory}), \
                patch.object(agent_usage.time, "time", return_value=1000) as clock:
            fetch = Mock(return_value={"rows": [{"label": "5 hours", "used": 42}], "updated": 1000})
            opening = agent_usage.cached_usage("codex", fetch)
            clock.return_value = 1299
            self.assertEqual(agent_usage.cached_usage("codex", fetch), opening)
            fetch.assert_called_once()
            clock.return_value = 1300
            fetch.side_effect = agent_usage.Unavailable("Offline")
            failed = agent_usage.cached_usage("codex", fetch)
            self.assertEqual(failed["rows"], opening["rows"])
            self.assertEqual(failed["error"], "Offline")
            self.assertEqual(agent_usage.cached_usage("codex", fetch), failed)
            fetch.side_effect = None
            agent_usage.cached_usage("codex", fetch, fresh=True)
            self.assertEqual(fetch.call_count, 3)

    def test_proxy_cache_is_scoped_to_connection(self):
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"XDG_CACHE_HOME": directory}):
            fetch = Mock(return_value={"rows": [{"label": "Requests", "value": "9"}]})
            agent_usage.cached_usage("proxy", fetch, base="https://one.example")
            agent_usage.cached_usage("proxy", fetch, base="https://one.example")
            agent_usage.cached_usage("proxy", fetch, base="https://two.example")
            self.assertEqual(fetch.call_count, 2)

    def proxy(self, routes):
        server = ThreadingHTTPServer(("127.0.0.1", 0), ProxyFixture)
        server.url = f"http://127.0.0.1:{server.server_port}"
        server.routes = routes
        server.requests = []
        worker = threading.Thread(target=server.serve_forever)
        worker.start()
        self.addCleanup(worker.join)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        return server

    def test_proxy_reads_passive_limits_and_hides_credential_metadata(self):
        server = self.proxy({
            "/v8/management/credentials": (200, {"files": [
                {"type": "codex", "email": "private@example.test", "id_token": "private",
                 "success": 12, "failed": 1,
                 "quota": {"observed_at": "2026-11-25T00:00:00Z", "signals": {
                     "X-Codex-Primary-Used-Percent": "42", "X-Codex-Primary-Reset-At": "1795604400",
                     "X-Codex-Primary-Window-Minutes": "300",
                 }}},
                {"provider": "claude", "success": 8, "failed": 2,
                 "quota": {"signals": {"Anthropic-Ratelimit-Unified-7d-Utilization": "0.75"}}},
                {"provider": "codex", "disabled": True},
            ]})
        })
        result = agent_usage.proxy_fetch(server.url, "fixture-key")
        self.assertEqual(server.requests, [("/v8/management/credentials", "Bearer fixture-key")])
        self.assertEqual([(row.get("group"), row["label"], row.get("used", row.get("value")))
                          for row in result["rows"]],
                         [("Codex 1", "5 hours", 42), ("Claude 1", "7 days", 75),
                          (None, "Successful account requests", "20"), (None, "Failed account requests", "3")])
        self.assertNotIn("private", json.dumps(result))
        self.assertGreater(result["rows"][0]["observed"], 0)
        self.assertEqual(result["rows"][0]["reset"], 1795604400)

    def test_reset_timestamps_accept_epoch_strings_and_iso(self):
        for value in ("1795604400", 1795604400000, "2026-11-25T11:00:00Z"):
            with self.subTest(value=value):
                self.assertEqual(agent_usage.reset_time(value), 1795604400)

    def test_proxy_falls_back_to_legacy_stats_without_reading_queue(self):
        server = self.proxy({
            "/v0/management/usage": (200, {"usage": {"total_requests": 0, "total_tokens": 6}})
        })
        result = agent_usage.proxy_fetch(server.url, "fixture-key")
        self.assertEqual(result["rows"], [{"label": "Requests", "value": "0"},
                                          {"label": "Tokens", "value": "6"}])
        self.assertEqual([path for path, _ in server.requests], [
            "/v8/management/credentials", "/v0/management/auth-files", "/v0/management/usage",
        ])

    def test_proxy_does_not_forward_management_key_on_redirect(self):
        server = self.proxy({"/v8/management/credentials": (302, {})})
        with self.assertRaisesRegex(agent_usage.Unavailable, "HTTP 302"):
            agent_usage.proxy_fetch(server.url, "fixture-key")
        self.assertEqual(server.requests, [("/v8/management/credentials", "Bearer fixture-key")])
        self.assertEqual(agent_usage.proxy_base(server.url + "/v0/management/"), server.url)
        for url in ("http://remote.example", "https://u:p@example", "https://example?secret=1"):
            with self.subTest(url=url), self.assertRaises(agent_usage.Unavailable):
                agent_usage.proxy_base(url)

    def test_claude_status_line_capture_only_persists_limits(self):
        script = Path(agent_usage.__file__).resolve()
        with tempfile.TemporaryDirectory() as directory:
            env = {**os.environ, "XDG_CACHE_HOME": directory}
            payload = {"session_id": "private", "rate_limits": {"five_hour": {"used_percentage": 0}}}
            capture = subprocess.run([sys.executable, script, "capture-claude"],
                                     input=json.dumps(payload), env=env, text=True, capture_output=True, check=True)
            self.assertEqual(capture.stdout, "")
            reply = subprocess.check_output([sys.executable, script, "claude"], env=env, text=True)
            self.assertEqual(json.loads(reply)["rows"], [{"label": "5 hours", "used": 0, "reset": 0}])
            self.assertEqual((Path(directory) / "nonchalant" / "claude-usage.json").stat().st_mode & 0o777, 0o600)

    def fake_cli(self, name, script):
        """Install a stand-in CLI on the helper's PATH only."""
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        command = Path(directory.name) / name
        command.write_text(f"#!{sys.executable}\n" + script)
        command.chmod(0o700)
        path = directory.name + os.pathsep + agent_usage.CLI_ENV.get("PATH", "")
        patcher = patch.dict(agent_usage.CLI_ENV, {"PATH": path})
        patcher.start()
        self.addCleanup(patcher.stop)

    def grok_billing(self, billing):
        self.fake_cli("grok", f"""import json, sys
billing = {json.dumps(billing)!r}
for line in sys.stdin:
    message = json.loads(line)
    if message.get("method") == "initialize":
        result = {{"protocolVersion": 1}}
    elif message.get("method") == "_x.ai/billing":
        result = json.loads(billing)
    else:
        continue
    print(json.dumps({{"jsonrpc": "2.0", "id": message["id"], "result": result}}), flush=True)
""")
        return agent_usage.grok()

    def test_grok_reads_weekly_and_monthly_credit_periods(self):
        weekly = self.grok_billing({"config": {
            "creditUsagePercent": 37.5,
            "currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY", "end": "2026-12-07T00:00:00Z"},
        }})
        self.assertEqual(weekly["rows"], [{"label": "Weekly credits", "used": 37.5, "reset": 1796601600.0}])
        monthly = self.grok_billing({
            "config": {"currentPeriod": {"type": "USAGE_PERIOD_TYPE_MONTHLY"}},
            "monthlyLimit": {"val": 200},
            "usage": {"totalUsed": {"val": 50}},
            "billingCycle": {"billingPeriodEnd": "1798761600"},
        })
        self.assertEqual(monthly["rows"], [{"label": "Monthly credits", "used": 25.0, "reset": 1798761600.0}])
        with self.assertRaises(agent_usage.Unavailable):
            self.grok_billing({"config": {}})

    def test_antigravity_reads_grouped_quota_windows_and_resets(self):
        reply = {"command": {"name": "usage", "data": {"groups": [
            {"name": "Gemini Pro", "buckets": [
                {"window": "5h", "remaining_fraction": 0.75, "reset_time": "2026-12-01T10:00:00Z"},
                {"window": "weekly", "remaining_fraction": 0.1, "reset_time": 1796601600000},
            ]},
            {"name": "Claude", "buckets": [
                {"name": "Daily", "remaining_fraction": 1},
                {"window": "5h"},
            ]},
        ]}}}
        self.fake_cli("agy", f"import sys\nsys.stdout.write({json.dumps(reply)!r})\n")
        rows = agent_usage.antigravity()["rows"]
        self.assertEqual(rows, [
            {"label": "5 hours", "used": 25.0, "reset": 1796119200.0, "group": "Gemini Pro"},
            {"label": "7 days", "used": 90.0, "reset": 1796601600.0, "group": "Gemini Pro"},
            {"label": "Daily", "used": 0, "reset": 0, "group": "Claude"},
        ])
        self.fake_cli("agy", "import sys\nsys.exit(1)\n")
        with self.assertRaises(agent_usage.Unavailable):
            agent_usage.antigravity()


if __name__ == "__main__":
    unittest.main()
