pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.dashboard.widgets

DeckCard {
    id: root
    objectName: "deckTodayWeather"
    required property bool compact
    order: 1
    padding: WeatherService.dataAvailable ? 0 : Styling.fontSize(0)
    spacing: 0

    WeatherWidget {
        id: sky
        visible: WeatherService.dataAvailable
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Styling.radius(-2)
        showDebugControls: false
        sceneOnly: true
        animationsEnabled: visible && DeckMotion.enabled

        // Layered ridges pick up the same dawn, daylight and dusk tones as the sky.
        Canvas {
            anchors.fill: parent
            readonly property color tint: sky.topColor
            onTintChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.scale(width, height);
                for (let layer = 0; layer < 3; layer++) {
                    ctx.fillStyle = Qt.darker(tint, 1.05 + layer * 0.48);
                    ctx.beginPath();
                    ctx.moveTo(0, 1);
                    for (let i = 0; i <= 96; i++) {
                        const x = i / 96;
                        const t = x * 7 + layer * 2.3;
                        ctx.lineTo(x, 0.66 + layer * 0.103 + 0.06 * Math.sin(t)
                            + 0.028 * Math.sin(2.3 * t) + 0.008 * Math.sin(11 * t));
                    }
                    ctx.lineTo(1, 1);
                    ctx.closePath();
                    ctx.fill();
                }
            }
        }
        GridLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Styling.fontSize(0) * 0.8
            columns: root.compact ? 2 : 1
            rowSpacing: Styling.fontSize(0) * 0.3
            DeckLabel {
                text: Math.round(WeatherService.currentTemp) + "°"
                font.pixelSize: Styling.fontSize(0) * (root.compact ? 1.25 : 2.4)
                font.weight: Font.Bold
                color: root.shellPalette.whiteSource
            }
            DeckLabel {
                Layout.fillWidth: true
                text: WeatherService.effectiveWeatherDescription
                elide: Text.ElideRight
                color: root.shellPalette.whiteSource
                font.pixelSize: Styling.fontSize(-1)
            }
        }
        RowLayout {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Styling.fontSize(0) * 0.7
            DeckLabel {
                text: "↑" + Math.round(WeatherService.maxTemp) + "° ↓" + Math.round(WeatherService.minTemp) + "°"
                color: root.shellPalette.whiteSource
                font.pixelSize: Styling.fontSize(-2)
            }
            Item { Layout.fillWidth: true }
            DeckLabel {
                visible: WeatherService.sunset !== "" && sky.width > Styling.fontSize(0) * 12
                text: "Sunset " + WeatherService.sunset
                color: root.shellPalette.whiteSource
                font.pixelSize: Styling.fontSize(-2)
            }
        }
    }
    StyledText {
        visible: !WeatherService.dataAvailable
        Layout.fillWidth: true
        text: WeatherService.isLoading ? "Fetching weather…" : "Weather unavailable"
        color: root.shellPalette.overSurfaceVariant
        wrapMode: Text.WordWrap
    }
}
