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
        required property string name
        required property string value
        Layout.fillHeight: true
        Layout.fillWidth: true
        DeckLabel {
            text: parent.name
            color: root.shellPalette.overSurfaceVariant
            font.pixelSize: Styling.fontSize(-2)
        }
        DeckLabel {
            Layout.fillWidth: true
            text: parent.value
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            font.pixelSize: Styling.fontSize(-2)
            font.weight: Font.Medium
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
                DeckLabel {
                    Layout.fillWidth: true
                    text: SystemResources.cpuModel || "Reading system information…"
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Reading {
                    name: "Clock"
                    value: SystemResources.cpuFrequency > 0 ? (SystemResources.cpuFrequency / 1000).toFixed(2) + " GHz" : "—"
                }
                Reading {
                    name: "Temperature"
                    value: SystemResources.cpuTemp >= 0 ? SystemResources.cpuTemp + " °C" : "—"
                }
                Reading {
                    name: "Memory"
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
                    DeckLabel {
                        Layout.fillWidth: true
                        text: SystemResources.gpuNames[gpu.index] || "GPU " + (gpu.index + 1)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Reading {
                        name: "Load"
                        value: Math.round(SystemResources.gpuUsages[gpu.index] ?? 0) + "%"
                            + (gpu.temperature >= 0 ? " · " + gpu.temperature + " °C" : "")
                    }
                    Reading {
                        visible: gpu.total > 0
                        name: "VRAM"
                        value: root.gigabytes((SystemResources.gpuVramUsed[gpu.index] ?? 0) / 1024)
                            + " / " + root.gigabytes(gpu.total / 1024) + " GB"
                    }
                }
            }
            DeckCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                order: 2 + SystemResources.gpuCount
                Reading { name: "Download"; value: root.rate(SystemResources.networkDownloadSpeed) }
                Reading { name: "Upload"; value: root.rate(SystemResources.networkUploadSpeed) }
            }
        }
    }
}
