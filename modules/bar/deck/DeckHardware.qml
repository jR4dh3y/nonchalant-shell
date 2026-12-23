pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.impl
import qs.modules.components
import qs.modules.theme

DeckCard {
    id: root
    required property string modelName
    readonly property string brand: {
        if (/ryzen|radeon|vega|\bamd\b/i.test(modelName)) return "amd";
        if (/geforce|nvidia|\b[rg]tx\b/i.test(modelName)) return "nvidia";
        if (/intel|\barc\b/i.test(modelName)) return "intel";
        return "";
    }
    readonly property color accent: brand === "nvidia" ? shellPalette.green
        : brand === "intel" ? shellPalette.primary
        : /ryzen/i.test(modelName) ? shellPalette.warning : shellPalette.danger

    background: StyledRect {
        variant: "pane"
        enableBorder: false
        radius: Styling.radius(-2)
        IconImage {
            anchors.right: parent.right
            anchors.rightMargin: root.padding
            anchors.top: parent.top
            anchors.topMargin: (parent.height - height) / 2 - parent.height * 0.14
            width: Math.min(parent.width * 0.33, parent.height * (root.brand === "amd" ? 1.4 : 0.77))
            height: width
            sourceSize: Qt.size(Styling.fontSize(0) * 18, Styling.fontSize(0) * 18)
            source: root.brand ? Qt.resolvedUrl("../../../assets/hardware/" + root.brand + ".svg") : ""
            color: root.accent
            opacity: 0.23
        }
    }
    DeckLabel {
        Layout.fillWidth: true
        text: root.modelName.split(" / ")[0].replace(/^(AMD|NVIDIA|Intel)\s+/i, "")
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        Accessible.name: root.modelName
        HoverHandler { id: hover }
        StyledToolTip { show: hover.hovered; tooltipText: root.modelName }
    }
}
