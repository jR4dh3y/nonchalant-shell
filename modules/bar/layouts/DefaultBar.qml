import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.config
import qs.modules.bar.agentusage
import qs.modules.bar.clock
import qs.modules.bar.systray
import qs.modules.bar.workspaces
import qs.modules.bar.audioformat
import qs.modules.services
import qs.modules.theme
import ".."

Item {
    id: root

    required property ShellScreen screen

    readonly property bool fullscreenOnScreen: CompositorService.fullscreenOutputs.indexOf(root.screen.name) !== -1
    readonly property bool reveal: !CompositorService.overviewOpen && !fullscreenOnScreen
    readonly property bool bottomPosition: (Config.bar?.position ?? "top") === "bottom"

    readonly property real outerRadius: Styling.radius(0)
    readonly property real innerRadius: outerRadius
    readonly property int barPadding: barBg.padding
    readonly property int barTargetHeight: horizontalContent.implicitHeight + 2 * barPadding
    readonly property int totalBarHeight: barTargetHeight + barBg.outerMargin

    // Keep one floating gap at the screen edge and another below the bar so
    // tiled windows do not touch the pills.
    readonly property int baseOuterMargin: barBg.outerMargin * 2
    readonly property bool shadowsEnabled: false

    property alias barHitbox: hitbox
    readonly property alias timerInputActive: clock.timeToolsOpen
    readonly property alias dashboardInputActive: clock.menuOpen
    readonly property alias popupInputActive: usageButton.popupOpen
    readonly property alias dashboardHitbox: clock.dashboardHitbox

    Item {
        id: hitbox
        width: root.width
        // Only the input area collapses while hidden. The position stays put
        // so the bar inside can slide out instead of jumping with the box.
        height: root.reveal ? root.totalBarHeight : 0
        y: root.bottomPosition ? root.height - root.totalBarHeight : 0

        Item {
            id: bar
            x: barBg.outerMargin
            y: root.bottomPosition ? 0 : barBg.outerMargin
            width: parent.width - barBg.outerMargin * 2
            height: root.barTargetHeight

            // Hidden for overview and fullscreen: retracts past the screen
            // edge on a monotonic curve, springs back in with the island's
            // overshoot.
            property real retraction: 0
            transform: Translate {
                y: (root.bottomPosition ? 1 : -1) * bar.retraction * (root.totalBarHeight + barBg.outerMargin)
            }

            states: State {
                name: "hidden"
                when: !root.reveal
                PropertyChanges {
                    bar.retraction: 1
                    bar.opacity: 0
                }
            }

            transitions: [
                Transition {
                    from: "hidden"
                    enabled: Motion.enabled
                    ParallelAnimation {
                        NumberAnimation {
                            property: "retraction"
                            duration: Motion.expandDuration
                            easing.type: Easing.OutBack
                            easing.overshoot: Motion.overshoot
                        }
                        NumberAnimation {
                            property: "opacity"
                            duration: Motion.fadeInDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                },
                Transition {
                    to: "hidden"
                    enabled: Motion.enabled
                    NumberAnimation {
                        properties: "retraction,opacity"
                        duration: Motion.collapseDuration
                        easing.type: Easing.InCubic
                    }
                }
            ]

            BarBg {
                id: barBg
                anchors.fill: parent

                Item {
                    id: horizontalContent
                    anchors.fill: parent
                    implicitHeight: 36

                    NonchalantTaskbar {
                        id: nonchalantTaskbar
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: implicitWidth
                        height: implicitHeight
                        bar: root
                    }

                    SystemMonitorButton {
                        anchors.left: nonchalantTaskbar.right
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        bar: root
                        startRadius: root.outerRadius
                        endRadius: root.outerRadius
                        enableShadow: root.shadowsEnabled
                    }

                    Clock {
                        id: clock
                        anchors.centerIn: parent
                        width: implicitWidth
                        height: implicitHeight
                        bar: root
                        layerEnabled: root.shadowsEnabled
                        startRadius: root.outerRadius
                        endRadius: root.outerRadius
                    }

                    RowLayout {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 36
                        spacing: 4

                        AgentUsageButton {
                            id: usageButton
                            standalone: true
                            filled: true
                            enabled: root.reveal
                            controlSize: parent.height
                            edgeItem: bar
                        }

                        AudioFormatBadge {
                            enableShadow: root.shadowsEnabled
                            startRadius: root.outerRadius
                            endRadius: root.innerRadius
                        }

                        SysTray {
                            enableShadow: root.shadowsEnabled
                            startRadius: root.innerRadius
                            endRadius: root.innerRadius
                        }

                        VolumeSlider {
                            bar: root
                            layerEnabled: root.shadowsEnabled
                            startRadius: root.innerRadius
                            endRadius: root.innerRadius
                        }

                        MicSlider {
                            bar: root
                            layerEnabled: root.shadowsEnabled
                            startRadius: root.innerRadius
                            endRadius: root.innerRadius
                        }

                        BrightnessSlider {
                            bar: root
                            layerEnabled: root.shadowsEnabled
                            startRadius: root.innerRadius
                            endRadius: root.innerRadius
                        }

                        BatteryIndicator {
                            layerEnabled: root.shadowsEnabled
                            startRadius: root.innerRadius
                            endRadius: root.outerRadius
                        }
                    }
                }
            }
        }
    }
}
