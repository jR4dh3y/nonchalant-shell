import QtQuick
import qs.modules.theme

ShaderEffect {
    id: root
    required property color tint
    property bool active: true
    property bool vertical: false
    property real corner: Math.min(width, height) / 2
    property real phase: 0
    readonly property real upright: vertical ? 1 : 0
    readonly property real aspect: vertical ? height / Math.max(1, width) : width / Math.max(1, height)
    readonly property real rounding: corner / Math.max(1, vertical ? width : height)
    readonly property color gleam: DisplayPalettes.forItem(root).whiteSource
    anchors.fill: parent
    visible: active && DeckMotion.enabled && width > 0 && height > 0
    fragmentShader: "charge.frag.qsb"
    NumberAnimation on phase {
        running: root.visible
        from: 0
        to: 1
        loops: Animation.Infinite
        duration: DeckMotion.openDuration * (root.vertical ? 9 : 5)
    }
}
