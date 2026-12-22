pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import qs.config
import qs.modules.components
import qs.modules.services
import qs.modules.theme

// Device hotplug changes the scrollable list, never the fader geometry.
GridLayout {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    required property ShellScreen screen
    // The dash's settled page width; the rack needs about thirty font sizes beside the levels.
    required property real pageWidth
    signal menuRequested(string page)
    signal settingsRequested(string page)
    readonly property bool stacked: pageWidth < Styling.fontSize(0) * 30
    columns: stacked ? 1 : 2
    rowSpacing: Styling.fontSize(0) * 0.5
    columnSpacing: rowSpacing

    component LevelCard: DeckCard {
        Layout.fillWidth: false
        Layout.preferredWidth: Styling.fontSize(0) * 5.4
        Layout.fillHeight: true
        padding: root.columnSpacing
        default property alias channel: slot.data

        Item {
            id: slot
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    RowLayout {
        objectName: "deckChannels"
        Layout.alignment: Qt.AlignHCenter
        Layout.fillHeight: !root.stacked
        Layout.preferredHeight: root.stacked ? root.height * 0.42 : -1
        spacing: root.columnSpacing
        LevelCard {
            objectName: "deckOutputCard"
            order: 0
            DeckChannel {
                objectName: "deckOutput"
                anchors.centerIn: parent
                height: parent.height
                muteCapable: true
                label: "Output"
                glyph: Audio.sink?.audio?.muted ? Icons.speakerSlash : Icons.speakerHigh
                value: Audio.sink?.audio?.volume ?? 0
                available: Audio.sink?.audio !== undefined && Audio.sink?.audio !== null
                muted: Audio.sink?.audio?.muted ?? false
                onMuteRequested: Audio.toggleMute()
                onEdited: value => Audio.setVolume(value)
            }
        }
        LevelCard {
            order: 1
            DeckChannel {
                objectName: "deckInput"
                levelColor: root.shellPalette.secondary
                anchors.centerIn: parent
                height: parent.height
                muteCapable: true
                label: "Mic"
                glyph: Audio.source?.audio?.muted ? Icons.micSlash : Icons.mic
                value: Audio.source?.audio?.volume ?? 0
                available: Audio.source?.audio !== undefined && Audio.source?.audio !== null
                muted: Audio.source?.audio?.muted ?? false
                onMuteRequested: Audio.toggleMicMute()
                onEdited: value => Audio.setMicVolume(value)
            }
        }
        LevelCard {
            order: 2
            visible: display.available
            DeckChannel {
                objectName: "deckDisplay"
                anchors.centerIn: parent
                height: parent.height
                label: "Display"
                glyph: Icons.sun
                value: Brightness.getMonitorForScreen(root.screen)?.brightness ?? 0
                available: Brightness.getMonitorForScreen(root.screen)?.ready ?? false
                id: display
                onEdited: value => Brightness.setBrightnessForScreen(root.screen, value)
            }
        }
    }

    ColumnLayout {
        objectName: "deckRack"
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Styling.fontSize(0) * 0.5

        DeckCard {
            objectName: "deckQuickToggles"
            Layout.fillWidth: true
            order: 1
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                uniformCellWidths: true
                rowSpacing: Styling.fontSize(0) * 0.4
                columnSpacing: rowSpacing
                DeckAction {
                    objectName: "deckToggleWifi"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    kind: DeckAction.Action
                    labelAlignment: Text.AlignLeft
                    accent: true
                    controlHeight: Styling.fontSize(0) * 2.6
                    glyph: NetworkService.wifiEnabled ? Icons.wifiHigh : Icons.wifiOff
                    readonly property string connectedName: NetworkService.wifiConnected ? NetworkService.activeSsid : ""
                    centerContents: true
                    maximumLabelWidth: width
                    selected: NetworkService.wifiEnabled
                    enabled: !NetworkService.isUpdating
                    description: "Wi-Fi" + (connectedName ? " · " + connectedName : "") + " · Right-click for networks"
                    onClicked: NetworkService.toggleWifi()
                    onSecondaryClicked: root.menuRequested("wifi")
                }
                DeckAction {
                    objectName: "deckToggleBluetooth"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    kind: DeckAction.Action
                    labelAlignment: Text.AlignLeft
                    accent: true
                    controlHeight: Styling.fontSize(0) * 2.6
                    glyph: BluetoothService.enabled ? Icons.bluetooth : Icons.bluetoothOff
                    readonly property string connectedName: BluetoothService.firstConnectedDeviceName || ""
                    centerContents: true
                    maximumLabelWidth: width
                    selected: BluetoothService.enabled
                    enabled: !BluetoothService.isUpdating
                    description: "Bluetooth" + (connectedName ? " · " + connectedName : "") + " · Right-click for devices"
                    onClicked: BluetoothService.toggle()
                    onSecondaryClicked: root.menuRequested("bluetooth")
                }
                DeckAction {
                    objectName: "deckToggleDnd"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    kind: DeckAction.Action
                    labelAlignment: Text.AlignLeft
                    accent: true
                    controlHeight: Styling.fontSize(0) * 2.6
                    glyph: Notifications.silent ? Icons.bellSlash : Icons.bell
                    centerContents: true
                    description: "Do not disturb"
                    maximumLabelWidth: width
                    selected: Notifications.silent
                    onClicked: Notifications.toggleSilent()
                }
                DeckAction {
                    objectName: "deckToggleNight"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    kind: DeckAction.Action
                    labelAlignment: Text.AlignLeft
                    accent: true
                    controlHeight: Styling.fontSize(0) * 2.6
                    glyph: Icons.nightLight
                    centerContents: true
                    description: "Night light"
                    maximumLabelWidth: width
                    selected: NightLightService.active
                    onClicked: NightLightService.toggle()
                }
            }
        }

        DeckCard {
            objectName: "deckPlaybackSection"
            Layout.fillWidth: true
            visible: MprisController.activePlayer !== null
            order: 2
            DeckMedia {
                objectName: "deckMedia"
                Layout.fillWidth: true
            }
        }

        DeckCard {
            objectName: "deckDeviceSection"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.maximumHeight: Math.max(outputs.implicitHeight, Styling.fontSize(0) * 2) + padding * 2
            Layout.minimumHeight: Styling.fontSize(0) * 2 + padding * 2
            order: 3
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ScrollView {
                    id: devices
                    objectName: "deckOutputDevices"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: Styling.fontSize(0) * 2
                    contentWidth: availableWidth
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ColumnLayout {
                        id: outputs
                        width: devices.availableWidth
                        spacing: Styling.fontSize(0) * 0.2
                        Repeater {
                            model: Audio.outputDevices
                            DeckAction {
                                required property PwNode modelData
                                objectName: "deckOutputDevice-" + (modelData?.id ?? "")
                                Layout.fillWidth: true
                                controlHeight: Styling.fontSize(0) * 1.9
                                label: Audio.friendlyDeviceName(modelData)
                                glyph: modelData === Audio.sink ? Icons.check : Icons.speakerHigh
                                selected: modelData === Audio.sink
                                accent: true
                                maximumLabelWidth: width
                                onClicked: if (modelData) Audio.setDefaultSink(modelData)
                            }
                        }
                        StyledText {
                            visible: Audio.outputDevices.length === 0
                            text: "No output devices"
                            color: root.shellPalette.overSurfaceVariant
                            font.pixelSize: Styling.fontSize(-1)
                        }
                    }
                }
                DeckAction {
                    Layout.alignment: Qt.AlignTop
                    objectName: "deckMixer"
                    kind: DeckAction.Icon
                    controlHeight: Styling.fontSize(0) * 1.7
                    glyph: Icons.faders
                    description: "Per-app volume"
                    onClicked: root.settingsRequested("audio")
                }
            }
        }
        Item { Layout.fillHeight: true; Layout.preferredHeight: 0 }
    }
}
