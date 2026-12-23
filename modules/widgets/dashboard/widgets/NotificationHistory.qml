import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.modules.notifications
import qs.config
import qs.modules.globals

Item {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    readonly property bool isClearing: clearMotion.running
    NotificationClear { id: clearMotion; targetItem: notificationList }

    Shortcut {
        sequence: "Ctrl+L"
        enabled: root.visible && root.enabled && GlobalStates.dashboardOpen && GlobalStates.dashboardCurrentTab === 0 && !isClearing
        onActivated: clearMotion.clear()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        StyledRect {
            id: notificationPane
            variant: "pane"
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Styling.radius(4)
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Layout.maximumHeight: 32
                    spacing: 4

                    StyledRect {
                        id: titleRect
                        variant: "internalbg"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Styling.radius(0)

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            anchors.centerIn: parent
                            text: "Notifications"
                            font.family: Config.defaultFont
                            font.pixelSize: Config.theme.fontSize
                            font.weight: Font.Bold
                            color: titleRect.item
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }

                    StyledRect {
                        id: dndToggle
                        variant: Notifications.silent ? "primary" : (dndHover.containsMouse ? "focus" : "internalbg")
                        Layout.preferredWidth: 32
                        Layout.fillHeight: true
                        radius: Notifications.silent ? Styling.radius(-4) : Styling.radius(0)

                        readonly property color dndItem: Notifications.silent ? itemColor : Styling.srItem("overprimary", root.shellPalette)

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            anchors.centerIn: parent
                            text: Notifications.silent ? Icons.bellZ : Icons.bell
                            textFormat: Text.RichText
                            font.family: Icons.font
                            font.pixelSize: 18
                            color: dndToggle.dndItem
                        }

                        MouseArea {
                            id: dndHover
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: Notifications.silent = !Notifications.silent
                        }
                    }

                    StyledRect {
                        id: clearButton
                        variant: root.isClearing ? "focus" : (broomHover.pressed ? "error" : (broomHover.containsMouse ? "focus" : "internalbg"))
                        Layout.preferredWidth: 32
                        Layout.fillHeight: true
                        radius: Styling.radius(0)

                        readonly property color clearItem: root.isClearing ? root.shellPalette.overSurfaceVariant : (broomHover.pressed ? itemColor : Styling.srItem("overerror", root.shellPalette))

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            anchors.centerIn: parent
                            text: Icons.broom
                            textFormat: Text.RichText
                            font.family: Icons.font
                            font.pixelSize: 18
                            color: clearButton.clearItem
                        }

                        MouseArea {
                            id: broomHover
                            anchors.fill: parent
                            cursorShape: root.isClearing ? Qt.ArrowCursor : Qt.PointingHandCursor
                            hoverEnabled: true
                            enabled: !root.isClearing
                            onClicked: clearMotion.clear()
                        }
                    }
                }

                ClippingRectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"
                    radius: Styling.radius(0)

                    Flickable {
                        id: flickable
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: notificationList.contentHeight
                        clip: true

                        WheelHandler {
                            target: flickable
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => {
                                flickable.contentY = Math.max(0, Math.min(Math.max(0, flickable.contentHeight - flickable.height), flickable.contentY - event.angleDelta.y));
                            }
                        }

                        ListView {
                            id: notificationList
                            width: parent.width
                            height: contentHeight
                            spacing: 4
                            model: ScriptModel { values: Notifications.appNameList }
                            displaced: Transition {
                                NumberAnimation { properties: "y"; duration: Motion.collapseDuration; easing.type: Easing.OutCubic }
                            }
                            interactive: false
                            cacheBuffer: 200
                            reuseItems: false

                            delegate: NotificationGroup {
                                required property int index
                                required property string modelData
                                width: notificationList.width
                                notificationGroup: Notifications.groupsByAppName[modelData]
                                expanded: false
                                popup: false
                            }
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 16
                visible: Notifications.appNameList.length === 0

                Image {
                    mipmap: true
                    source: Qt.resolvedUrl("../../../../assets/nonchalant/nonchalant-logo.svg")
                    opacity: 0.25
                    sourceSize.width: 64
                    sourceSize.height: 64
                    fillMode: Image.PreserveAspectFit
                    anchors.horizontalCenter: parent.horizontalCenter
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        brightness: 1.0
                        colorization: 1.0
                        colorizationColor: Styling.srItem("pane", root.shellPalette)
                    }
                }
            }
        }
    }
}
