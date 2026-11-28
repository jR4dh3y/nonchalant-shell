pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

Singleton {
    id: root

    readonly property bool enabled: Config.barReady && (Config.bar?.agentUsage?.enabled ?? false)
    readonly property list<string> selected: Config.bar?.agentUsage?.providers ?? []
    readonly property string preferred: Config.bar?.agentUsage?.preferred ?? ""
    readonly property string proxyUrl: Config.bar?.agentUsage?.proxyUrl ?? ""
    readonly property string scriptPath: Quickshell.shellDir + "/scripts/agent_usage.py"
    readonly property string claudeCommand: "python3 '" + scriptPath.replace(/'/g, "'\\''") + "' capture-claude"
    readonly property real refreshPeriod: 300000
    property real now: Date.now()

    readonly property list<UsageSource> sources: [
        UsageSource { key: "codex"; label: "Codex" },
        UsageSource { key: "grok"; label: "Grok Build" },
        UsageSource { key: "claude"; label: "Claude Code" },
        UsageSource { key: "agy"; label: "Antigravity (agy)" },
        UsageSource { key: "proxy"; label: "CLIProxyAPI" }
    ]
    readonly property list<UsageSource> activeSources: sources.filter(source => source.active)
    readonly property UsageSource featured: {
        const pinned = activeSources.find(source => source.key === root.preferred);
        if (pinned)
            return pinned;
        let best = null;
        for (const source of activeSources) {
            if (!source.stale && source.used >= 0 && (!best || best.used < source.used))
                best = source;
        }
        return best;
    }
    readonly property string badgeText: featured && !featured.stale && featured.used >= 0
        ? Math.round(100 - featured.used) + "%" : ""
    readonly property string description: badgeText ? featured.label + " · " + badgeText + " left" : "Agent Usage"
    readonly property bool refreshing: activeSources.some(source => source.refreshing)
    readonly property bool proxyBusy: credentialProcess.running
    property string proxyMessage: ""
    property bool proxyError: false
    signal proxyKeySaved()

    function refresh(force: bool): void {
        if (!root.enabled)
            return;
        for (const source of root.activeSources)
            source.refresh(force);
    }

    function chooseSource(key: string, active: bool): void {
        const settings = Config.bar?.agentUsage;
        if (!settings)
            return;
        if (active && !root.selected.includes(key))
            settings.providers = [...root.selected, key];
        else if (!active)
            settings.providers = root.selected.filter(value => value !== key);
        if (!active && settings.preferred === key)
            settings.preferred = "";
    }

    function changeProxy(action: string, url: string, key: string): void {
        if (root.proxyBusy)
            return;
        root.proxyMessage = "";
        root.proxyError = false;
        credentialProcess.pendingKey = key;
        credentialProcess.action = action;
        credentialProcess.command = ["python3", root.scriptPath, action, url];
        credentialProcess.running = true;
    }

    Process {
        id: credentialProcess
        property string pendingKey: ""
        property string action: ""
        stdinEnabled: true
        stdout: StdioCollector { id: credentialOutput }
        onRunningChanged: if (!running) pendingKey = ""
        onStarted: {
            if (action === "store")
                write(JSON.stringify(pendingKey) + "\n");
            pendingKey = "";
        }
        onExited: {
            pendingKey = "";
            const operation = action;
            const output = credentialOutput.text;
            Qt.callLater(() => {
                let response;
                try {
                    response = JSON.parse(output);
                } catch (error) {
                    response = {};
                }
                if (!response.base) {
                    root.proxyError = true;
                    root.proxyMessage = response.error || "Could not update the proxy connection.";
                    return;
                }
                const settings = Config.bar?.agentUsage;
                if (!settings)
                    return;
                if (operation === "store") {
                    const sameUrl = settings.proxyUrl === response.base;
                    settings.proxyUrl = response.base;
                    root.proxyMessage = "Management key saved.";
                    root.proxyKeySaved();
                    if (sameUrl)
                        root.sources.find(source => source.key === "proxy")?.invalidate(true);
                } else {
                    if (settings.proxyUrl === response.base)
                        settings.proxyUrl = "";
                    root.proxyMessage = "Management key removed.";
                }
            });
        }
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.activeSources.length > 0 && SuspendManager.wakeReady
        onTriggered: {
            root.now = Date.now();
            root.refresh(false);
        }
    }

    Connections {
        target: SuspendManager
        function onWakeReadyChanged() {
            if (SuspendManager.wakeReady && root.enabled) {
                root.now = Date.now();
                root.refresh(false);
            }
        }
    }

    component UsageSource: QtObject {
        id: source

        required property string key
        required property string label
        readonly property bool active: root.enabled && root.selected.includes(key)
        readonly property string target: key === "proxy" ? root.proxyUrl : ""
        readonly property bool ready: active && (key !== "proxy" || target !== "")
        readonly property bool refreshing: process.running
        readonly property bool stale: updated > 0 && (errorText !== ""
            || (key === "claude" && root.now - updated * 1000 > root.refreshPeriod * 3))
        property string errorText: ""
        property real updated: 0
        readonly property real used: {
            let highest = -1;
            for (let index = 0; index < accounts.count; index++) {
                const meters = accounts.get(index)?.meters;
                for (let meterIndex = 0; meterIndex < (meters?.count ?? 0); meterIndex++) {
                    const meter = meters.get(meterIndex);
                    if (!meter.resetsAt || meter.resetsAt * 1000 > root.now)
                        highest = Math.max(highest, meter.used);
                }
            }
            return highest;
        }
        property real refreshAfter: 0
        property bool needsFreshCheck: false
        property int revision: 0
        readonly property ListModel accounts: ListModel {}
        readonly property ListModel metrics: ListModel {}

        function applySnapshot(snapshot: var): void {
            const groups = new Map();
            accounts.clear();
            metrics.clear();
            for (const row of snapshot.rows) {
                if (typeof row.used !== "number") {
                    metrics.append({ heading: row.label, value: row.value ?? "" });
                    continue;
                }
                const name = row.group || label;
                if (!groups.has(name))
                    groups.set(name, []);
                groups.get(name).push({
                    heading: row.label, used: row.used,
                    resetsAt: row.reset ?? 0, observedAt: row.observed ?? 0
                });
            }
            for (const [name, meters] of groups) {
                const short = meters.find(meter => meter.heading === "5 hours");
                const week = meters.find(meter => meter.heading === "7 days" || meter.heading === "Weekly credits");
                const ordered = [short, week, ...meters.filter(meter => meter !== short && meter !== week)].filter(Boolean);
                // Older proxy snapshots also identify the underlying provider in the account label.
                const provider = key === "proxy"
                    ? (name.startsWith("Codex ") ? "codex" : name.startsWith("Claude ") ? "claude" : key)
                    : key;
                accounts.append({ name: name, accent: accounts.count, logoProvider: provider, meters: ordered });
            }
            updated = snapshot.updated ?? 0;
            root.now = Date.now();
            errorText = "";
        }

        function invalidate(fresh: bool): void {
            if (process.running && process.revision === revision)
                process.signal(15); // SIGTERM lets the helper clean up its CLI.
            revision++;
            refreshAfter = 0;
            needsFreshCheck = fresh;
            updated = 0;
            errorText = "";
            accounts.clear();
            metrics.clear();
            Qt.callLater(() => source.refresh(false));
        }

        function refresh(force: bool): void {
            const fresh = force || needsFreshCheck;
            if (!ready || !SuspendManager.wakeReady || process.running || (!fresh && Date.now() < refreshAfter))
                return;
            needsFreshCheck = false;
            process.revision = source.revision;
            process.command = ["python3", root.scriptPath, key];
            if (key === "proxy")
                process.command = [...process.command, target];
            if (fresh)
                process.command = [...process.command, "--fresh"];
            process.running = true;
        }

        onReadyChanged: invalidate(false)
        onTargetChanged: invalidate(false)
        Component.onCompleted: Qt.callLater(() => source.refresh(false))

        property Process process: Process {
            id: process
            property int revision: 0
            stdout: StdioCollector { id: reply }
            onStarted: if (revision !== source.revision) signal(15)
            onExited: {
                const requestRevision = revision;
                const output = reply.text;
                if (requestRevision === source.revision)
                    source.refreshAfter = Date.now() + root.refreshPeriod;
                Qt.callLater(() => {
                    if (!source.ready)
                        return;
                    if (requestRevision !== source.revision) {
                        source.refresh(false);
                        return;
                    }
                    try {
                        const snapshot = JSON.parse(output);
                        if (typeof snapshot.checked === "number" && snapshot.checked > 0)
                            source.refreshAfter = Math.min(Date.now(), snapshot.checked * 1000) + root.refreshPeriod;
                        if (!Array.isArray(snapshot.rows)) {
                            source.errorText = snapshot.error || "Usage is unavailable.";
                            return;
                        }
                        source.applySnapshot(snapshot);
                        source.errorText = snapshot.error ?? "";
                    } catch (error) {
                        source.errorText = "Could not read usage data.";
                    }
                });
            }
        }
    }
}
