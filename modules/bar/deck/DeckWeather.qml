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
        objectName: "deckWeatherScene"
        visible: WeatherService.dataAvailable
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Styling.radius(-2)
        showDebugControls: false
        sceneOnly: true
        dayTop: Qt.tint(Qt.darker(root.shellPalette.cyanSource, 1.6), Qt.alpha(root.shellPalette.blueSource, 0.36))
        dayMid: Qt.tint(Qt.lighter(dayTop, 1.7), Qt.alpha(root.shellPalette.whiteSource, 0.48))
        dayBot: Qt.tint(eveningBot, Qt.alpha(root.shellPalette.whiteSource, 0.72))
        readonly property bool storm: weatherEffect === "thunderstorm"
        readonly property bool snowy: weatherEffect === "snow"
        readonly property color skyInk: blend.day > 0.55 && !storm ? Qt.darker(dayTop, 4.5) : root.shellPalette.whiteSource
        readonly property color haze: storm ? nightMid : snowy ? root.shellPalette.whiteSource : root.shellPalette.outline
        readonly property real cover: !isOvercast ? 0 : storm ? 0.86 : weatherEffect === "fog" ? 0.72 : weatherEffect === "rain" ? 0.54 : 0.32
        topColor: Qt.tint(blendColors(dayTop, eveningTop, nightTop, blend), Qt.alpha(haze, cover))
        midColor: Qt.tint(blendColors(dayMid, eveningMid, nightMid, blend), Qt.alpha(haze, cover * 0.8))
        botColor: Qt.tint(blendColors(dayBot, eveningBot, nightBot, blend), Qt.alpha(haze, cover * 0.6))
        animationsEnabled: visible && DeckMotion.enabled

        // Layered ridges pick up the same dawn, daylight and dusk tones as the sky.
        Canvas {
            anchors.fill: parent
            readonly property color tint: sky.topColor
            readonly property real daylight: sky.blend.day * (1 - sky.cover * 0.8)
            onDaylightChanged: requestPaint()
            onTintChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.scale(width, height);
                for (let layer = 0; layer < 3; layer++) {
                    const ridge = Qt.darker(Qt.tint(sky.dayMid, Qt.alpha(root.shellPalette.green, layer * 0.24)), 1.1 + layer * 0.74);
                    ctx.fillStyle = Qt.tint(Qt.darker(tint, 1.05 + layer * 0.48), Qt.alpha(ridge, daylight));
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
                color: sky.skyInk
            }
            DeckLabel {
                Layout.fillWidth: true
                text: WeatherService.effectiveWeatherDescription
                elide: Text.ElideRight
                color: sky.skyInk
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
