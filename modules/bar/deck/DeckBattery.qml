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
                ShaderEffect {
                    id: flow
                    objectName: "deckChargeFlow"
                    anchors.fill: parent
                    visible: Battery.isCharging && DeckMotion.enabled && width > 0
                    property real phase: 0
                    readonly property color tint: fill.color
                    readonly property real aspect: width / Math.max(1, height)
                    readonly property color gleam: root.shellPalette.whiteSource
                    fragmentShader: "charge.frag.qsb"
                    NumberAnimation on phase {
                        running: flow.visible
                        from: 0
                        to: 1
                        loops: Animation.Infinite
                        duration: DeckMotion.openDuration * 5
                    }
                }
                Behavior on width { NumberAnimation { duration: DeckMotion.resizeDuration; easing.type: DeckMotion.travelEasing } }
            }
        }
        DeckLabel {
            objectName: "deckChargeStatus"
            text: Battery.isCharging ? (Battery.timeToFull ? Battery.timeToFull + " to full" : "Charging")
                : Battery.isPluggedIn ? "Plugged in" : (Battery.timeToEmpty ? Battery.timeToEmpty + " left" : "On battery")
            Layout.maximumWidth: root.width * 0.38
            elide: Text.ElideRight
            color: root.shellPalette.overSurfaceVariant
            font.pixelSize: Styling.fontSize(-1)
        }
    }
}
