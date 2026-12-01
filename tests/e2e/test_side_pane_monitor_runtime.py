"""Verify the side-pane system monitor keeps tiles readable when rows are added."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
QML = r'''
import QtQuick
import QtTest
import Quickshell
import qs.config
import qs.modules.services
import qs.modules.widgets.dashboard.widgets

ShellRoot {
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 460
        implicitHeight: 700
        SidePaneSystemMonitor {
            id: monitor
            width: 420
            height: 640
        }
        TestCase {
            name: "SidePaneMonitor"
            when: Config.initialLoadComplete

            function tiles(grid) {
                return grid.children.filter(child => child.variant === "internalbg")
            }

            function test_tiles_keep_content_height_and_scroll() {
                const scroller = findChild(monitor, "sidePaneMonitorScroller")
                verify(scroller !== null)
                const grid = scroller.contentItem.children[0]
                SystemResources.validDisks = ["/"]
                tryVerify(() => tiles(grid).length === 4)
                tryCompare(scroller, "interactive", false)

                SystemResources.gpuCount = 2
                SystemResources.gpuDetected = true
                SystemResources.validDisks = ["/", "/home", "/data", "/backup", "/media", "/srv"]
                monitor.height = 260
                tryVerify(() => tiles(grid).length === 11)
                tryVerify(() => scroller.contentHeight > scroller.height, 2000, "extra rows overflow the pane")
                verify(scroller.interactive, "overflowing rows can be scrolled")
                for (const tile of tiles(grid)) {
                    const content = tile.children.find(child => child.implicitHeight > 0)
                    verify(tile.height >= content.implicitHeight, "tile " + tile.key + " keeps its readings visible")
                }
                scroller.contentY = scroller.contentHeight - scroller.height
                compare(scroller.contentY, scroller.contentHeight - scroller.height)
                console.log("SIDE_PANE_MONITOR_PASSED")
            }

            function cleanupTestCase() { Qt.quit() }
        }
        Timer {
            interval: 15000
            running: true
            onTriggered: { console.error("SIDE_PANE_MONITOR_TIMEOUT"); Qt.quit() }
        }
    }
}
'''


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"),
                     "Quickshell and D-Bus are required for the runtime check")
class SidePaneMonitorRuntimeTests(unittest.TestCase):
    def test_crowded_monitor_scrolls(self):
        with tempfile.TemporaryDirectory(prefix="nonchalant-monitor-") as directory:
            fixture = Path(directory)
            for name in ("modules", "config", "assets", "scripts", "version"):
                (fixture / name).symlink_to(ROOT / name, target_is_directory=(ROOT / name).is_dir())
            (fixture / "shell.qml").write_text(QML)
            home = fixture / "home"
            (home / ".config/nonchalant/config").mkdir(parents=True)
            runtime = fixture / "runtime"
            runtime.mkdir(mode=0o700)
            bus_config = fixture / "dbus.conf"
            bus_config.write_text('<busconfig><type>session</type><auth>EXTERNAL</auth>'
                f'<listen>unix:path={runtime / "bus"}</listen>'
                '<policy context="default"><allow send_destination="*"/>'
                '<allow receive_sender="*"/><allow own="*"/></policy></busconfig>')
            env = {**os.environ, "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"),
                   "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
                   "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(runtime),
                   "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                   "NONCHALANT_COMPOSITOR": "niri", "NIRI_SOCKET": str(fixture / "no-compositor.sock")}
            for key in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE",
                        "DBUS_SESSION_BUS_ADDRESS", "DBUS_STARTER_ADDRESS", "DBUS_STARTER_BUS_TYPE"):
                env.pop(key, None)
            result = subprocess.run(["dbus-run-session", f"--config-file={bus_config}", "--", "qs", "-p", str(fixture),
                                     "--no-duplicate", "--no-color"],
                                    env=env, capture_output=True, text=True, timeout=25)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("SIDE_PANE_MONITOR_PASSED", output, output)
            self.assertNotIn("FAIL!", output, output)
            self.assertNotIn("SIDE_PANE_MONITOR_TIMEOUT", output, output)
            self.assertNotIn("Binding loop", output, output)


if __name__ == "__main__":
    unittest.main()
