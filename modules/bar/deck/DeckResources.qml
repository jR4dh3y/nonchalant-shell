pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.components
import qs.modules.services
import qs.modules.theme

// Same channel grammar as Controls, read-only: meters on the left, detail rack on the right.
GridLayout {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    readonly property bool sampled: SystemResources.cpuModel !== "" || SystemResources.ramTotal > 0
    readonly property bool stacked: width < Styling.fontSize(0) * 29
    columns: stacked ? 1 : 2
    columnSpacing: Styling.fontSize(0) * 0.5
    rowSpacing: columnSpacing

    function gigabytes(kilobytes: real): string {
        return (kilobytes / 1048576).toFixed(1);
    }
    function rate(bytes: real): string {
        return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + " MB/s"
            : bytes >= 1024 ? Math.round(bytes / 1024) + " KB/s" : Math.round(bytes) + " B/s";
    }

    DeckCard {
        objectName: "deckMeterCard"
        Layout.fillWidth: root.stacked
        Layout.preferredHeight: root.stacked ? root.height * 0.45 : -1
        Layout.fillHeight: true
        order: 0
        RowLayout {
            objectName: "deckMeters"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Styling.fontSize(0) * 0.25
            DeckChannel {
                objectName: "deckMeterCpu"
                Layout.fillHeight: true
                Layout.fillWidth: root.stacked
                Layout.preferredWidth: Styling.fontSize(0) * 4.4
                interactive: false
                label: "CPU"
                glyph: Icons.cpu
                available: root.sampled
                value: SystemResources.cpuUsage / 100
                levelColor: root.shellPalette[root.shellPalette.metricRole("cpu", SystemResources.cpuUsage)]
            }
            DeckChannel {
                objectName: "deckMeterMemory"
                Layout.fillHeight: true
                Layout.fillWidth: root.stacked
                Layout.preferredWidth: Styling.fontSize(0) * 4.4
                interactive: false
                label: "Memory"
                glyph: Icons.ram
                available: root.sampled
                value: SystemResources.ramUsage / 100
                levelColor: root.shellPalette[root.shellPalette.metricRole("memory", SystemResources.ramUsage)]
            }
            DeckChannel {
                objectName: "deckMeterGpu"
                visible: SystemResources.gpuDetected
                Layout.fillHeight: true
                Layout.fillWidth: root.stacked
                Layout.preferredWidth: Styling.fontSize(0) * 4.4
                interactive: false
                label: "GPU"
                glyph: Icons.gpu
                value: SystemResources.gpuUsage / 100
                levelColor: root.shellPalette[root.shellPalette.metricRole("gpu", SystemResources.gpuUsage)]
            }
            DeckChannel {
                objectName: "deckMeterHeat"
                visible: !SystemResources.gpuDetected
                Layout.fillHeight: true
                Layout.fillWidth: root.stacked
                Layout.preferredWidth: Styling.fontSize(0) * 4.4
                interactive: false
                label: "Heat"
                glyph: Icons.thermometer
                available: SystemResources.cpuTemp >= 0
                value: Math.max(0, SystemResources.cpuTemp) / 100
                levelColor: SystemResources.cpuTemp >= 90 ? root.shellPalette.danger : root.shellPalette.primary
                readout: available ? String(SystemResources.cpuTemp) : "—"
                unit: available ? "°C" : ""
            }
        }
    }

    component Reading: RowLayout {
        id: reading
        required property string name
        required property string glyph
        required property string value
        property real fraction: -1
        property color accent: root.shellPalette.primary
        Layout.fillHeight: true
        Layout.fillWidth: true
        spacing: root.columnSpacing
        StyledText {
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
            text: reading.value
            font.pixelSize: Styling.fontSize(-2)
            font.weight: Font.Medium
        }
    }

    component Traffic: RowLayout {
        required property string glyph
        required property real speed
        required property color accent
        id: traffic
        Layout.fillWidth: true
        Layout.fillHeight: true
        StyledText { text: traffic.glyph; font.family: Icons.font; color: traffic.accent }
        Canvas {
            id: chart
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
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const peak = Math.max(1, ...history);
                ctx.fillStyle = traffic.accent;
                const step = width / 32;
                for (let i = 0; i < history.length; ++i) {
                    const h = Math.max(height * 0.08, height * history[i] / peak);
                    ctx.fillRect(width - (history.length - i) * step, height - h, step * 0.7, h);
                }
            }
        }
        DeckLabel {
            text: root.rate(traffic.speed)
            font.pixelSize: Styling.fontSize(-2)
        }
    }

    ScrollView {
        id: rack
        objectName: "deckResourceRack"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: rack.availableWidth
            height: Math.max(implicitHeight, rack.availableHeight)
            spacing: root.rowSpacing
            DeckCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                order: 1
                DeckHardware {
                    modelName: SystemResources.cpuModel || "Reading system information…"
                    fallbackIcon: Icons.cpu
                }
                RowLayout {
                    Layout.fillWidth: true
                    Reading {
                        name: "Clock"
                        glyph: Icons.gauge
                        value: SystemResources.cpuFrequency > 0 ? (SystemResources.cpuFrequency / 1000).toFixed(2) + " GHz" : "—"
                    }
                    Reading {
                        name: "Temperature"
                        glyph: Icons.thermometer
                        accent: root.shellPalette.tertiary
                        value: SystemResources.cpuTemp >= 0 ? SystemResources.cpuTemp + " °C" : "—"
                    }
                }
                Reading {
                    name: "Memory"
                    glyph: Icons.ram
                    accent: root.shellPalette.secondary
                    fraction: SystemResources.ramUsage / 100
                    value: SystemResources.ramTotal > 0 ? root.gigabytes(SystemResources.ramUsed) + " / " + root.gigabytes(SystemResources.ramTotal) + " GB" : "—"
                }
            }
            Repeater {
                model: SystemResources.gpuCount
                DeckCard {
                    id: gpu
                    required property int index
                    readonly property real total: SystemResources.gpuVramTotal[index] ?? 0
                    readonly property int temperature: SystemResources.gpuTemps[index] ?? -1
                    objectName: "deckGpu-" + index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    order: 2 + index
                    DeckHardware {
                        modelName: SystemResources.gpuNames[gpu.index] || "GPU " + (gpu.index + 1)
                        fallbackIcon: Icons.gpu
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.columnSpacing
                        Reading {
                            name: "Load"
                            glyph: Icons.gauge
                            fraction: (SystemResources.gpuUsages[gpu.index] ?? 0) / 100
                            value: Math.round(fraction * 100) + "%"
                        }
                        Reading {
                            visible: gpu.temperature >= 0
                            Layout.fillWidth: false
                            name: "Temperature"
                            glyph: Icons.thermometer
                            accent: root.shellPalette.tertiary
                            value: gpu.temperature + " °C"
                        }
                    }
                    Reading {
                        visible: gpu.total > 0
                        name: "VRAM"
                        glyph: Icons.ram
                        accent: root.shellPalette.secondary
                        fraction: (SystemResources.gpuVramUsed[gpu.index] ?? 0) / Math.max(1, gpu.total)
                        value: root.gigabytes((SystemResources.gpuVramUsed[gpu.index] ?? 0) / 1024)
                            + " / " + root.gigabytes(gpu.total / 1024) + " GB"
                    }
                }
            }
            DeckCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                order: 2 + SystemResources.gpuCount
                Traffic { glyph: Icons.arrowDown; speed: SystemResources.networkDownloadSpeed; accent: root.shellPalette.primary }
                Traffic { glyph: Icons.arrowUp; speed: SystemResources.networkUploadSpeed; accent: root.shellPalette.secondary }
            }
        }
    }
}
