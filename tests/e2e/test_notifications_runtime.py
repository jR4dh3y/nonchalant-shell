import shutil
import unittest

from tests.e2e.isolated_qs import run_qml

QML = r"""
import QtQuick
import QtTest
import Quickshell.Io
import Quickshell
import qs.config
import qs.modules.services
import qs.modules.services.compositor
import qs.modules.notifications
import qs.modules.bar.island

ShellRoot {
    CompositorState {
        id: compositor
        outputs: [
            CompositorOutput { id: left; name: "A"; focused: true },
            CompositorOutput { id: right; name: "B"; focused: !left.focused }
        ]
    }
    FloatingWindow {
        visible: true
        implicitWidth: 500
        implicitHeight: 700
        NotificationToastStack {
            id: stack
            screenName: "A"
        }
        NotificationToastStack { id: other; screenName: "B" }
        IslandNotificationBanner { id: banner; visible: false }
        NotificationGroup {
            id: history
            property int index: 0
            width: 380
            visible: !stack.hasPopups
            notificationGroup: Notifications.groupsByAppName.Nonchalant ?? null
        }
        NotificationClear { id: clearMotion; targetItem: history }
        Process {
            id: sender
            command: ["sh", "-c", "id=$(notify-send -p First initial) && sleep 0.4 && notify-send -r $id Second updated"]
        }
        TestCase {
            name: "Notifications"
            when: Config.initialLoadComplete
            function test_clear() {
                const old = Notifications.notifyInternal({summary:"Old", popup:false, appIcon:"https://example.invalid/icon"})
                compare(old.appIcon, "")
                const restored = Notifications.jsonToNotif(Notifications.notifToJSON(old))
                compare(restored.appIcon, "")
                restored.destroy()
                clearMotion.clear()
                Notifications.notifyInternal({summary:"New", popup:false})
                tryCompare(clearMotion, "running", false)
                compare(Notifications.list.length, 1)
                compare(Notifications.list[0].summary, "New")
                compare(history.opacity, 1)
                Notifications.discardAllNotifications()
                console.log("CLEAR_PASSED")
            }
            function test_replacement() {
                sender.running = true
                tryVerify(() => Notifications.list[0]?.summary === "First")
                Notifications.clearPopupById(Notifications.list[0].id)
                compare(Notifications.popupList.length, 0)
                tryVerify(() => Notifications.list[0]?.summary === "Second")
                compare(Notifications.list.length, 1)
                compare(Notifications.popupList[0].body, "updated")
                console.log("REPLACEMENT_PASSED")
                Notifications.discardAllNotifications()
            }
            function test_stack() {
                Config.bar.style = "default"
                compare(Quickshell.screens.length, 2)
                CompositorService.backend.state = compositor
                compare(Visibilities.popupScreenName, "A")
                let clicks = 0
                const one = Notifications.notifyInternal({summary:"One", time:100, expireTimeout:10000,
                    actionHandlers: {"default": () => clicks++}})

                left.focused = false
                tryCompare(Visibilities, "popupScreenName", "B")
                compare(stack.popupCount, 1)
                compare(other.popupCount, 0)
                compare(Notifications.selectPopupScreen(["B"], "A"), "B")
                const two = Notifications.notifyInternal({summary:"Two", time:200, expireTimeout:10000})
                tryCompare(stack, "popupCount", 2)
                tryVerify(() => stack.hitbox.height > 100)
                const survivor = stack.hitbox.children[1]
                compare(survivor.notifId, two.id)
                tryCompare(survivor, "reveal", 1)
                const originalY = survivor.y
                verify(originalY > 0)
                const dismiss = findChild(stack.hitbox.children[0], "toastDismiss")
                verify(dismiss !== null)
                mouseClick(dismiss)
                tryCompare(stack, "popupCount", 1)
                compare(clicks, 0)
                compare(stack.hitbox.children[0], survivor)
                tryVerify(() => survivor.y > 0 && survivor.y < originalY)
                tryCompare(survivor, "y", 0)
                mouseClick(survivor)
                compare(Notifications.popupList.length, 1)
                banner.dismissCurrent()
                compare(Notifications.popupList.length, 0)
                Notifications.notifyInternal({summary:"On B", appName:"New app"})
                tryCompare(other, "popupCount", 1)
                compare(stack.popupCount, 0)
                Notifications.discardNotification(other.hitbox.children[0].notifId)
                left.focused = true
                history.expanded = true
                tryVerify(() => history.height > 0)
                Notifications.discardNotification(two.id)
                compare(Notifications.groupsByAppName.Nonchalant.time, 100)
                Notifications.notifyInternal({summary:"Burst A", expireTimeout:100})
                Notifications.notifyInternal({summary:"Burst B", expireTimeout:100})
                tryCompare(stack, "popupCount", 0, 3000)
                compare(Notifications.list.length, 3)
                compare(Notifications.popupScreenName, "")
                compare(stack.visible, false)
                Notifications.discardAllNotifications()
                Notifications.notifyInternal({summary:"Action", actionHandlers: {"default": () => clicks++}})
                tryCompare(stack, "popupCount", 1)
                mouseClick(stack.hitbox.children[0])
                tryCompare(stack, "popupCount", 0)
                compare(clicks, 1)
                console.log("NOTIFICATIONS_PASSED")
            }
            function cleanupTestCase() { Qt.quit() }
        }
        Timer { interval: 12000; running: true; onTriggered: Qt.quit() }
    }
}
"""


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session") and shutil.which("notify-send"), "Requires qs, D-Bus and notify-send")
class NotificationRuntimeTests(unittest.TestCase):
    def test_notifications(self):
        output = run_qml(self, QML, screens=("A", "B"))
        self.assertIn("CLEAR_PASSED", output, output)
        self.assertIn("REPLACEMENT_PASSED", output, output)
        self.assertNotIn("TypeError", output, output)
        self.assertNotIn("ReferenceError", output, output)
        self.assertIn("NOTIFICATIONS_PASSED", output, output)
