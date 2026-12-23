pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.modules.services
import qs.modules.theme
import qs.modules.components
import qs.config
import "notification_utils.js" as NotificationUtils

// In-panel toast stack. Enter: fade + light drop. Exit: fade + slight up.
// Avoid sliding on +x while the host is right-anchored (that looked like
// toasts "spawning away" off the right edge).
Item {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)

    // Name of the screen hosting this stack; toasts only show on the popup screen.
    required property string screenName
    readonly property bool onPopupScreen: Notifications.popupScreenName === root.screenName
    readonly property int popupCount: (root.onPopupScreen && Notifications.popupList) ? Notifications.popupList.length : 0
    readonly property bool hasPopups: popupCount > 0
    readonly property Item hitbox: (!isIsland && hasPopups) ? toastColumn : null
    readonly property bool isIsland: (Config.bar?.style ?? "default") === "island" || (Config.bar?.style ?? "default") === "pills"
    readonly property bool isLeft: (Config.bar?.style ?? "default") === "left"
    readonly property int edgeMargin: 12
    readonly property real cornerRadius: Styling.radius(4)

    visible: !isIsland && hasPopups
    width: isIsland ? Math.min(420, (parent ? parent.width - 32 : 420)) : 360
    height: Math.max(toastColumn.implicitHeight, 1)
    x: isIsland ? (parent ? Math.round((parent.width - width) / 2) : 0) : (parent ? parent.width - width - root.edgeMargin : 0)
    y: isIsland ? 38 : (isLeft ? root.edgeMargin : 56)
    z: isIsland ? 50 : 200

    Column {
        id: toastColumn
        width: parent.width
        spacing: 8
        move: Transition {
            NumberAnimation { properties: "y"; duration: Motion.collapseDuration; easing.type: Easing.OutCubic }
        }

        Repeater {
            // Diff by identity so removing one toast never transfers its
            // closing animation or disabled mouse area to the next one.
            model: ScriptModel {
                values: root.onPopupScreen && !root.isIsland ? Notifications.popupList : []
            }

            delegate: Item {
                id: toastRoot
                required property Notifications.Notif modelData
                readonly property Notifications.Notif notif: modelData
                readonly property int notifId: notif?.id ?? 0
                readonly property string appName: notif ? String(notif.appName || "") : ""
                readonly property string summary: notif ? String(notif.summary || "") : ""
                readonly property string body: NotificationUtils.processNotificationBody(notif?.body, appName)
                readonly property bool isCritical: NotificationUtils.isCriticalUrgency(notif?.urgency)

                property bool closing: false
                property real reveal: 0
                readonly property int contentPad: Math.max(Styling.radius(3), 12)
                readonly property int chromeSize: 20

                width: toastColumn.width
                height: Math.max(bodyCol.implicitHeight + contentPad * 2, 72)
                transformOrigin: Item.TopRight
                scale: 0.96 + 0.04 * reveal
                opacity: Math.min(1, reveal)
                transform: Translate { y: (toastRoot.reveal - 1) * Motion.drift * 2 }

                Component.onCompleted: enterMotion.start()
                Component.onDestruction: {
                    if (toastHover.hovered)
                        notif?.timer?.resume();
                }

                NumberAnimation {
                    id: enterMotion
                    target: toastRoot
                    property: "reveal"
                    to: 1
                    duration: Motion.expandDuration
                    easing.type: Easing.OutBack
                    easing.overshoot: Motion.overshoot
                }

                Connections {
                    target: toastRoot.notif
                    function onTimerChanged(): void {
                        if (toastRoot.closing && toastRoot.notif?.timer) {
                            exitMotion.stop();
                            toastRoot.closing = false;
                            enterMotion.restart();
                        }
                    }
                }

                function playExit(): void {
                    if (!closing) {
                        closing = true;
                        enterMotion.stop();
                        exitMotion.start();
                    }
                }

                NumberAnimation {
                    id: exitMotion
                    target: toastRoot
                    property: "reveal"
                    to: 0
                    duration: Motion.collapseDuration
                    easing.type: Easing.OutCubic
                    onFinished: Notifications.clearPopupById(toastRoot.notifId)
                }

                Connections {
                    target: Notifications
                    function onTimeoutWithAnimation(id) {
                        if (id === toastRoot.notifId)
                            toastRoot.playExit();
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !toastRoot.closing
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button !== Qt.LeftButton || Notifications.attemptInvokeAction(toastRoot.notifId, "default", false))
                            toastRoot.playExit();
                    }
                }

                FloatingSurface {
                    id: toastCard
                    anchors.fill: parent
                    contentVariant: "pane"
                    radius: root.isIsland ? root.cornerRadius : Styling.radius(8)
                    enableShadow: false
                    enableBorder: true

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: toastCard.radius
                        color: "transparent"
                        border.width: toastRoot.isCritical ? 2 : 0
                        border.color: root.shellPalette.danger
                        enabled: false
                        visible: toastRoot.isCritical
                    }

                    ColumnLayout {
                        id: bodyCol
                        // Content-driven height: inset on all sides via top/left/right
                        // margins + parent height = content + pad*2 (bottom pad free).
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: toastRoot.contentPad
                        }
                        spacing: 6

                        // Header: matching left/right chrome so edge inset stays even.
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Item {
                                Layout.preferredWidth: toastRoot.chromeSize
                                Layout.preferredHeight: toastRoot.chromeSize
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    renderType: Text.NativeRendering
                                    font.hintingPreference: Font.PreferFullHinting
                                    anchors.centerIn: parent
                                    text: toastRoot.isCritical ? Icons.alert : Icons.bell
                                    font.family: Icons.font
                                    font.pixelSize: 16
                                    color: toastRoot.isCritical ? root.shellPalette.danger : Styling.srItem("overprimary", root.shellPalette)
                                }
                            }

                            Text {
                                renderType: Text.NativeRendering
                                font.hintingPreference: Font.PreferFullHinting
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                textFormat: Text.PlainText
                            maximumLineCount: 1
                            text: toastRoot.appName || "Notification"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.DemiBold
                                color: root.shellPalette.overBackground
                                elide: Text.ElideRight
                            }

                            Item {
                                Layout.preferredWidth: toastRoot.chromeSize
                                Layout.preferredHeight: toastRoot.chromeSize
                                Layout.alignment: Qt.AlignVCenter

                                NotificationDismissButton {
                                    objectName: "toastDismiss"
                                    urgency: NotificationUtils.toUrgencyEnum(toastRoot.notif?.urgency, NotificationUrgency)
                                    enabled: !toastRoot.closing
                                    onClicked: toastRoot.playExit()
                                }
                            }
                        }

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            Layout.fillWidth: true
                            visible: toastRoot.summary.length > 0
                            text: toastRoot.summary
                            textFormat: Text.PlainText
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.family: Config.theme.font
                            font.pixelSize: Config.theme.fontSize
                            font.weight: Font.Medium
                            color: root.shellPalette.overBackground
                            wrapMode: Text.Wrap
                        }

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            Layout.fillWidth: true
                            visible: toastRoot.body.length > 0
                            text: toastRoot.body
                            textFormat: Text.StyledText
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            color: root.shellPalette.outline
                            wrapMode: Text.Wrap
                            maximumLineCount: 6
                            elide: Text.ElideRight
                        }
                    }
                }

                HoverHandler {
                    id: toastHover
                    enabled: !toastRoot.closing
                    onHoveredChanged: {
                        if (hovered)
                            toastRoot.notif?.timer?.pause();
                        else
                            toastRoot.notif?.timer?.resume();
                    }
                }
            }
        }
    }
}
