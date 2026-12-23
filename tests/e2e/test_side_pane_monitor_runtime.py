"""Verify the side-pane system monitor keeps tiles readable when rows are added."""

import shutil
import unittest

from tests.e2e.isolated_qs import run_qml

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
                SystemResources.gpuUsages = [1, 0]
                SystemResources.gpuTemps = [39, 54]
                SystemResources.gpuVramUsed = [1927 * 1024 * 1024, 0]
                SystemResources.gpuVramTotal = [4 * 1024 ** 3, 512 * 1024 ** 2]
                compare(monitor.tileData("gpu:0").detail, "1.9 / 4.0 GB · 39°C")
                compare(monitor.tileData("gpu:1").detail, "0.0 / 0.5 GB · 54°C")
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
        output = run_qml(self, QML)
        self.assertIn("SIDE_PANE_MONITOR_PASSED", output, output)
        self.assertNotIn("SIDE_PANE_MONITOR_TIMEOUT", output, output)


if __name__ == "__main__":
    unittest.main()
