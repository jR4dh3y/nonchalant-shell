pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.theme

RowLayout {
    id: root
    required property string modelName
    required property string fallbackIcon
    readonly property ShellPalette palette: DisplayPalettes.forItem(root)
    readonly property string family: {
        if (/ryzen/i.test(modelName)) return "ryzen";
        if (/geforce|nvidia|\b[rg]tx\b/i.test(modelName)) return "geforce";
        if (/radeon|vega/i.test(modelName)) return "radeon";
        if (/\barc\b/i.test(modelName)) return "arc";
        return "";
    }
    readonly property color accent: family === "ryzen" ? palette.warning
        : family === "geforce" ? palette.green : family === "radeon" ? palette.danger : palette.primary
    Layout.fillWidth: true
    spacing: Styling.fontSize(0) * 0.55

    // Family motifs use the display palette. Unrecognized hardware retains its device icon.
    Canvas {
        visible: root.family !== ""
        Layout.preferredWidth: Styling.fontSize(0) * 1.7
        Layout.preferredHeight: Layout.preferredWidth
        readonly property color ink: root.accent
        readonly property string motif: root.family
        onInkChanged: requestPaint()
        onMotifChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.scale(width, height);
            c.strokeStyle = ink;
            c.fillStyle = ink;
            c.lineWidth = 0.11;
            c.beginPath();
            if (motif === "ryzen") {
                c.lineWidth = 0.18;
                c.arc(0.5, 0.5, 0.36, 0.42, 6.36);
                c.stroke();
                c.beginPath();
                c.moveTo(0.54, 0.46);
                c.lineTo(0.94, 0.46);
                c.lineTo(0.94, 0.86);
                c.closePath();
                c.fill();
            } else if (motif === "geforce") {
                c.moveTo(0.06, 0.5);
                c.quadraticCurveTo(0.5, -0.12, 0.94, 0.5);
                c.quadraticCurveTo(0.5, 1.12, 0.06, 0.5);
                c.stroke();
                c.beginPath();
                c.arc(0.5, 0.5, 0.16, 0, Math.PI * 2);
                c.fill();
            } else if (motif === "radeon") {
                c.moveTo(0.08, 0.72);
                c.lineTo(0.08, 0.1);
                c.lineTo(0.9, 0.1);
                c.lineTo(0.9, 0.92);
                c.lineTo(0.28, 0.92);
                c.lineTo(0.48, 0.72);
                c.lineTo(0.7, 0.72);
                c.lineTo(0.7, 0.3);
                c.lineTo(0.28, 0.3);
                c.lineTo(0.28, 0.52);
                c.closePath();
                c.fill();
            } else if (motif === "arc") {
                c.lineWidth = 0.16;
                c.arc(0.5, 0.5, 0.37, 0.82, 6.5);
                c.stroke();
                c.beginPath();
                c.moveTo(0.24, 0.84);
                c.lineTo(0.56, 0.35);
                c.lineTo(0.85, 0.86);
                c.stroke();
            }
        }
    }
    StyledText {
        visible: root.family === ""
        text: root.fallbackIcon
        font.family: Icons.font
        color: root.accent
    }
    DeckLabel {
        Layout.fillWidth: true
        id: deviceLabel
        text: root.modelName.split(" / ")[0]
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        Accessible.name: root.modelName
        HoverHandler { id: hover }
        StyledToolTip { show: hover.hovered && (deviceLabel.truncated || deviceLabel.text !== root.modelName); tooltipText: root.modelName }
    }
}
