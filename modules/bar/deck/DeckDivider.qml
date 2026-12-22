import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.theme

StyledRect {
    required property real unit
    required property real inset
    Layout.preferredWidth: Math.max(1, Math.round(unit / 28))
    Layout.preferredHeight: unit * 0.5
    Layout.leftMargin: inset
    Layout.rightMargin: inset
    variant: "focus"
    color: DisplayPalettes.forItem(this).outline
    opacity: 0.4
    enableBorder: false
}
