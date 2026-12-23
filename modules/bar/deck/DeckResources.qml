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

    readonly property real valueWidth: Math.min(rack.availableWidth * 0.48, Styling.fontSize(0) * 8.6)

    function gigabytes(kilobytes: real): string {
        return (kilobytes / 1048576).toFixed(1);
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

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: root.rowSpacing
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
                DeckHardware {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    order: 1
                    modelName: SystemResources.cpuModel || "Reading system information…"
                    RowLayout {
                        Layout.fillWidth: true
                        DeckReading {
                            name: "Clock"
                            glyph: Icons.gauge
                            value: SystemResources.cpuFrequency > 0 ? (SystemResources.cpuFrequency / 1000).toFixed(2) + " GHz" : "—"
                        }
                        DeckReading {
                            name: "Temperature"
                            glyph: Icons.thermometer
                            accent: root.shellPalette.tertiary
                            value: SystemResources.cpuTemp >= 0 ? SystemResources.cpuTemp + " °C" : "—"
                        }
                    }
                }
                Repeater {
                    model: SystemResources.gpuCount
                    DeckHardware {
                        id: gpu
                        required property int index
                        readonly property real total: SystemResources.gpuVramTotal[index] ?? 0
                        readonly property int temperature: SystemResources.gpuTemps[index] ?? -1
                        objectName: "deckGpu-" + index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        order: 2 + index
                        modelName: SystemResources.gpuNames[gpu.index] || "GPU " + (gpu.index + 1)
                        DeckReading {
                            name: "Temperature"
                            glyph: Icons.thermometer
                            visible: gpu.temperature >= 0
                            accent: root.shellPalette.tertiary
                            value: gpu.temperature + " °C"
                        }
                        DeckReading {
                            visible: gpu.index > 0
                            name: "Load"
                            glyph: Icons.gauge
                            valueWidth: root.valueWidth
                            fraction: (SystemResources.gpuUsages[gpu.index] ?? 0) / 100
                            value: Math.round(fraction * 100) + "%"
                        }
                        DeckReading {
                            visible: gpu.total > 0
                            name: "VRAM"
                            glyph: Icons.ram
                            accent: root.shellPalette.secondary
                            valueWidth: root.valueWidth
                            fraction: (SystemResources.gpuVramUsed[gpu.index] ?? 0) / Math.max(1, gpu.total)
                            value: root.gigabytes((SystemResources.gpuVramUsed[gpu.index] ?? 0) / 1024)
                                + " / " + root.gigabytes(gpu.total / 1024) + " GB"
                        }
                    }
                }
            }
        }
        DeckCard {
            Layout.fillWidth: true
            Layout.preferredHeight: Styling.fontSize(0) * 5
            order: 2 + SystemResources.gpuCount
            DeckTraffic { objectName: "deckDownload"; name: "Download"; valueWidth: root.valueWidth; glyph: Icons.arrowDown; speed: SystemResources.networkDownloadSpeed; accent: root.shellPalette.primary }
            DeckTraffic { objectName: "deckUpload"; name: "Upload"; valueWidth: root.valueWidth; glyph: Icons.arrowUp; speed: SystemResources.networkUploadSpeed; accent: root.shellPalette.secondary }
        }
    }
}
