.pragma library

// Pure helpers for Notifications, kept free of QML so tests can run them
// under Node with fake history entries.

const DAY_MS = 24 * 60 * 60 * 1000;

// History entries older than this are dropped.
const maxAgeMs = 3 * DAY_MS;

// Notifications asking for a reboot stop applying once the machine reboots.
const rebootPattern = /\b(reboot|restart)\b/i;

// Status updates differ only in their numbers ("121 updates available",
// then "23 updates available"), so numbers are ignored when matching.
function supersedeKey(entry) {
    const body = String(entry.body || "").replace(/\d+/g, "#");
    return [entry.appName || "", entry.summary || "", body].join("|");
}

// Ids of history entries that no longer need attention:
// - older than maxAgeMs;
// - superseded by a newer entry from the same app with the same summary and
//   the same body apart from its numbers (updates, repeats);
// - asking for a reboot, and posted before the current boot.
// Entries still showing as a toast (popup) are never dropped, but they do
// supersede older entries. bootTimeMs <= 0 means the boot time is unknown, so
// the reboot rule is skipped.
function staleIds(entries, nowMs, bootTimeMs) {
    const stale = new Set();
    const newest = {};

    const drop = entry => {
        if (!entry.popup)
            stale.add(entry.id);
    };

    for (const entry of entries) {
        if (!entry)
            continue;
        const time = Number(entry.time) || 0;

        if (nowMs - time > maxAgeMs) {
            drop(entry);
            continue;
        }

        if (bootTimeMs > 0 && time < bootTimeMs
                && (rebootPattern.test(entry.summary || "") || rebootPattern.test(entry.body || ""))) {
            drop(entry);
            continue;
        }

        const key = supersedeKey(entry);
        const previous = newest[key];
        if (!previous) {
            newest[key] = entry;
        } else if (time >= (Number(previous.time) || 0)) {
            drop(previous);
            newest[key] = entry;
        } else {
            drop(entry);
        }
    }

    return Array.from(stale);
}
