pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme

ColumnLayout {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    spacing: Styling.fontSize(0) * 0.5
    DeckCard {
        objectName: "deckBatteryCharge"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Styling.fontSize(0) * 1.25
        order: 0
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            spacing: Styling.fontSize(0) * 0.6
            StyledText { text: Battery.getBatteryIcon(); font.family: Icons.font; font.pixelSize: Styling.fontSize(20); color: Battery.statusColor(root.shellPalette) }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText { text: Math.round(Battery.percentage) + "%"; font.pixelSize: Styling.fontSize(14); font.weight: Font.DemiBold }
                StyledText {
                    Layout.fillWidth: true
                    text: Battery.isCharging ? "Charging" + (Battery.timeToFull ? " · " + Battery.timeToFull + " to full" : "")
                        : Battery.isPluggedIn ? "Plugged in" : "On battery" + (Battery.timeToEmpty ? " · " + Battery.timeToEmpty + " left" : "")
                    wrapMode: Text.WordWrap
                    color: root.shellPalette.overSurfaceVariant
                    font.pixelSize: Styling.fontSize(-2)
                }
            }
        }
        StyledRect {
            Layout.fillWidth: true
            Layout.preferredHeight: root.spacing
            Layout.topMargin: root.spacing
            variant: "internalbg"
            radius: Styling.pillRadius(height)
            enableBorder: false
            StyledRect {
                height: parent.height
                width: parent.width * Math.min(1, Math.max(0, Battery.percentage / 100))
                variant: "primary"
                color: Battery.statusColor(root.shellPalette)
                radius: parent.radius
                enableBorder: false
                Behavior on width { NumberAnimation { duration: DeckMotion.resizeDuration; easing.type: DeckMotion.travelEasing } }
            }
        }
        Item { Layout.fillHeight: true }
    }
    DeckCard {
        objectName: "deckBatteryProfiles"
        Layout.fillWidth: true
        title: "Power profile"
        glyph: Icons.lightning
        order: 1
        visible: PowerProfile.availableProfiles.length > 0
        Repeater {
            model: PowerProfile.availableProfiles
            DeckAction {
                required property string modelData
                objectName: "deckProfile-" + modelData
                Layout.fillWidth: true
                accent: true
                label: PowerProfile.getProfileDisplayName(modelData)
                glyph: PowerProfile.getProfileIcon(modelData)
                controlHeight: Styling.fontSize(0) * 2.6
                selected: PowerProfile.currentProfile === modelData
                onClicked: PowerProfile.setProfile(modelData)
            }
        }
    }
}
