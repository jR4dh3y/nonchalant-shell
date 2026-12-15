"""Behavior tests for pruning stale notification history.

Runs modules/services/notification_history.js under Node with fake history
entries, so no notification server is needed.
"""

import json
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]

SCRIPT = r'''
const fs = require("fs");
const vm = require("vm");
const scope = {};
vm.createContext(scope);
vm.runInContext(fs.readFileSync(process.argv[1], "utf8").replace(/\.pragma\s+library;?/g, ""), scope);
const history = scope;

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const now = 100 * DAY;
const boot = now - 2 * HOUR;
const entry = (id, ageMs, appName, summary, body, extra) =>
    Object.assign({ id, time: now - ageMs, appName, summary, body, popup: false }, extra || {});

const entries = [
    entry(1, 14 * DAY, "kitty", "Claude Code", "Waiting for input"),
    entry(2, 2 * DAY, "Cachy-Update", "Cachy-Update", "121 updates available"),
    entry(3, 1 * DAY, "Cachy-Update", "Cachy-Update", "23 updates available"),
    entry(4, 1 * DAY, "CachyOS Update", "Reboot recommended!", "Reboot is recommended."),
    entry(5, 1 * HOUR, "Updater", "Restart required", "Restart to finish updating."),
    entry(6, 3 * HOUR, "niri", "Screenshot captured", "Paste it from the clipboard."),
    entry(7, 1 * HOUR, "niri", "Screenshot captured", "Paste it from the clipboard."),
    entry(8, 3 * HOUR, "Chat", "Alex", "See you at 5"),
    entry(9, 1 * HOUR, "Chat", "Alex", "Running late"),
    entry(10, 30 * DAY, "Mail", "Old", "Still on screen", { popup: true }),
    entry(11, 3 * HOUR, "Mail", "Inbox", "2 new messages"),
    entry(12, 0, "Mail", "Inbox", "5 new messages", { popup: true }),
];

console.log(JSON.stringify({
    stale: history.staleIds(entries, now, boot).sort((a, b) => a - b),
    unknownBoot: history.staleIds(entries, now, 0).sort((a, b) => a - b),
    empty: history.staleIds([], now, boot),
}));
'''


@unittest.skipIf(shutil.which("node") is None, "node is required")
class NotificationHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        out = subprocess.run(
            ["node", "-e", SCRIPT, str(ROOT / "modules/services/notification_history.js")],
            check=True, capture_output=True, text=True,
        ).stdout
        cls.r = json.loads(out)

    def test_old_entries_are_dropped(self):
        self.assertIn(1, self.r["stale"])

    def test_newer_update_supersedes_older_one(self):
        self.assertIn(2, self.r["stale"])
        self.assertNotIn(3, self.r["stale"])

    def test_repeats_keep_only_the_newest(self):
        self.assertIn(6, self.r["stale"])
        self.assertNotIn(7, self.r["stale"])

    def test_different_messages_are_kept(self):
        self.assertNotIn(8, self.r["stale"])
        self.assertNotIn(9, self.r["stale"])

    def test_reboot_request_answered_by_a_reboot(self):
        self.assertIn(4, self.r["stale"])
        # Posted after this boot: still needs a reboot.
        self.assertNotIn(5, self.r["stale"])

    def test_unknown_boot_time_keeps_reboot_requests(self):
        self.assertNotIn(4, self.r["unknownBoot"])

    def test_toasts_on_screen_are_kept_but_supersede(self):
        self.assertNotIn(10, self.r["stale"])
        self.assertNotIn(12, self.r["stale"])
        self.assertIn(11, self.r["stale"])

    def test_empty_history(self):
        self.assertEqual(self.r["empty"], [])


if __name__ == "__main__":
    unittest.main()
