pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme

DeckCard {
    id: root
    objectName: "deckBatteryCharge"
    visible: Battery.available
    order: 0
    RowLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        StyledText {
            text: Battery.getBatteryIcon()
            font.family: Icons.font
            font.pixelSize: Styling.fontSize(6)
            color: Battery.statusColor(root.shellPalette)
        }
        DeckLabel {
            objectName: "deckChargePercent"
            Layout.preferredWidth: Styling.fontSize(0) * 3.3
            horizontalAlignment: Text.AlignHCenter
            text: Math.round(Battery.percentage) + "%"
            font.pixelSize: Styling.fontSize(4)
            font.weight: Font.DemiBold
        }
        StyledRect {
            Layout.fillWidth: true
            objectName: "deckChargeTrack"
            Layout.minimumWidth: Styling.fontSize(0) * 3
            Layout.preferredHeight: Styling.fontSize(0) * 1.2
            variant: "internalbg"
            radius: Styling.pillRadius(height)
            enableBorder: false
            StyledRect {
                id: fill
                height: parent.height
                width: parent.width * Math.min(1, Math.max(0, Battery.percentage / 100))
                variant: "primary"
                color: Battery.statusColor(root.shellPalette)
                radius: Math.min(parent.radius, width / 2)
                enableBorder: false
                DeckWave {
                    objectName: "deckChargeFlow"
                    active: Battery.isCharging
                    tint: fill.color
                }
                Behavior on width { NumberAnimation { duration: DeckMotion.resizeDuration; easing.type: DeckMotion.travelEasing } }
            }
        }
        DeckLabel {
            objectName: "deckChargeStatus"
            text: Battery.isCharging ? (Battery.timeToFull ? Battery.timeToFull + " to full" : "Charging")
                : Battery.isPluggedIn ? "Plugged in" : (Battery.timeToEmpty ? Battery.timeToEmpty + " left" : "On battery")
            Layout.preferredWidth: Math.min(root.width * 0.38, Styling.fontSize(0) * 9)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            color: root.shellPalette.overSurfaceVariant
            font.pixelSize: Styling.fontSize(-1)
        }
    }
}
