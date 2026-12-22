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
            text: Math.round(Battery.percentage) + "%"
            font.pixelSize: Styling.fontSize(4)
            font.weight: Font.DemiBold
        }
        StyledRect {
            Layout.fillWidth: true
            Layout.preferredHeight: root.spacing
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
        DeckLabel {
            text: Battery.isCharging ? (Battery.timeToFull ? Battery.timeToFull + " to full" : "Charging")
                : Battery.isPluggedIn ? "Plugged in" : (Battery.timeToEmpty ? Battery.timeToEmpty + " left" : "On battery")
            Layout.maximumWidth: root.width * 0.45
            elide: Text.ElideRight
            color: root.shellPalette.overSurfaceVariant
            font.pixelSize: Styling.fontSize(-1)
        }
    }
}
