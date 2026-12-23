pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.theme
import qs.modules.services

RowLayout {
    required property string name
    Accessible.role: Accessible.StaticText
    Accessible.name: name + " " + rate(speed)
    required property string glyph
    required property real speed
    required property color accent
    id: traffic
    required property real valueWidth
    function rate(bytes: real): string {
        return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + " MB/s"
            : bytes >= 1024 ? Math.round(bytes / 1024) + " KB/s" : Math.round(bytes) + " B/s";
    }
    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Styling.fontSize(0) * 0.5
    StyledText { Layout.preferredWidth: Styling.fontSize(0) * 1.2; text: traffic.glyph; font.family: Icons.font; color: traffic.accent }
    Canvas {
        id: chart
        objectName: traffic.objectName + "-chart"
        Layout.fillWidth: true
        Layout.preferredHeight: Styling.fontSize(0) * 1.4
        property list<real> history: []
        Connections {
            target: SystemResources
            function onNetworkSampled(): void {
                chart.history = chart.history.slice(-31).concat(traffic.speed);
                chart.requestPaint();
            }
        }
        Component.onCompleted: history = [traffic.speed]
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const peak = Math.max(1, ...history);
            ctx.fillStyle = Qt.alpha(traffic.accent, 0.2);
            ctx.fillRect(0, height * 0.92, width, height * 0.08);
            ctx.fillStyle = traffic.accent;
            const step = width / 32;
            for (let i = 0; i < history.length; ++i) {
                const h = Math.max(height * 0.08, height * history[i] / peak);
                ctx.fillRect(width - (history.length - i) * step, height - h, step * 0.7, h);
            }
        }
    }
    DeckLabel {
        Layout.preferredWidth: traffic.valueWidth
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideLeft
        text: traffic.rate(traffic.speed)
        font.pixelSize: Styling.fontSize(-2)
    }
}
