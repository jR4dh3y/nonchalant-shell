pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.theme

RowLayout {
    id: reading
    property real valueWidth: Styling.fontSize(0) * 5
    required property string name
    required property string glyph
    required property string value
    property real fraction: -1
    property color accent: DisplayPalettes.forItem(reading).primary
    Layout.fillHeight: true
    Layout.fillWidth: true
    spacing: Styling.fontSize(0) * 0.5
    StyledText {
        Layout.preferredWidth: Styling.fontSize(0) * 1.2
        text: reading.glyph
        font.family: Icons.font
        color: reading.accent
        Accessible.name: reading.name
        HoverHandler { id: hint }
        StyledToolTip { show: hint.hovered; tooltipText: reading.name }
    }
    StyledRect {
        visible: reading.fraction >= 0
        Layout.fillWidth: true
        Layout.preferredHeight: Styling.fontSize(0) * 0.75
        radius: Styling.pillRadius(height)
        variant: "internalbg"
        enableBorder: false
        StyledRect {
            height: parent.height
            width: parent.width * Math.min(1, Math.max(0, reading.fraction))
            radius: parent.radius
            variant: "primary"
            color: reading.accent
            enableBorder: false
            DeckWave { tint: reading.accent }
            Behavior on width {
                enabled: DeckMotion.enabled
                NumberAnimation { duration: DeckMotion.resizeDuration; easing.type: DeckMotion.travelEasing }
            }
        }
    }
    DeckLabel {
        Layout.preferredWidth: reading.valueWidth
        horizontalAlignment: reading.fraction < 0 ? Text.AlignLeft : Text.AlignRight
        elide: Text.ElideLeft
        text: reading.value
        font.pixelSize: Styling.fontSize(-2)
        font.weight: Font.Medium
    }
}
