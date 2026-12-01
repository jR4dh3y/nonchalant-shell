pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.config
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.modules.theme

FocusScope {
    id: root

    required property bool opened
    required property string screenName
    signal closeRequested()
    readonly property real em: Styling.fontSize(0)
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    objectName: "agentUsagePanel"
    implicitWidth: em * 32
    implicitHeight: Math.min(em * 24, providerList.implicitHeight + footer.implicitHeight + root.em * 0.45)
    focus: opened

    function togglePin(key: string): void {
        const settings = Config.bar?.agentUsage;
        if (!settings)
            return;
        settings.preferred = AgentUsage.preferred === key ? "" : key;
    }

    // Tab moves focus without scrolling; keep the focused meter in view.
    function ensureVisible(item: Item): void {
        const top = item.mapToItem(providerList, 0, 0).y;
        const bottom = top + item.height;
        const maxY = Math.max(0, scroll.contentHeight - scroll.height);
        if (top < scroll.contentY)
            scroll.contentY = Math.max(0, top);
        else if (bottom > scroll.contentY + scroll.height)
            scroll.contentY = Math.min(maxY, bottom - scroll.height);
    }

    function openSettings(): void {
        root.closeRequested();
        if (!GlobalStates.settingsWindowVisible)
            GlobalShortcuts.toggleSettings(root.screenName);
        GlobalStates.openSettings("shell", "agent-usage");
    }

    onOpenedChanged: {
        if (opened) {
            scroll.contentY = 0;
            AgentUsage.refresh(false);
        }
    }
    Component.onCompleted: if (opened) AgentUsage.refresh(false)

    ColumnLayout {
        anchors.fill: parent
        spacing: root.em * 0.45

        Flickable {
            id: scroll
            objectName: "agentUsageScroll"
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: providerList.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: providerList
                width: scroll.width
                spacing: root.em * 0.45

                StyledText {
                    visible: AgentUsage.activeSources.length === 0
                    text: "No providers enabled. Open settings to add one."
                    color: root.shellPalette.overSurfaceVariant
                    font.pixelSize: Styling.fontSize(-1)
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }

                Repeater {
                    model: AgentUsage.activeSources

                    delegate: ColumnLayout {
                        id: provider
                        required property AgentUsage.UsageSource modelData
                        readonly property bool hasMeters: (modelData.accounts?.count ?? 0) > 0
                        readonly property bool hasMetrics: (modelData.metrics?.count ?? 0) > 0
                        readonly property string statusDetail: {
                            const source = provider.modelData;
                            if (source.errorText)
                                return (source.stale ? "Stale · " : "") + source.errorText;
                            if (!source.ready)
                                return "Add your proxy connection in settings.";
                            if (source.stale)
                                return "Stale · Waiting for a new Claude Code status-line update.";
                            if (source.refreshing && !provider.hasMeters && !provider.hasMetrics)
                                return "Refreshing…";
                            return "";
                        }

                        Layout.fillWidth: true
                        spacing: root.em * 0.35

                        Repeater {
                            model: provider.modelData.accounts

                            delegate: GridLayout {
                                id: grid
                                required property string name
                                required property int accent
                                required property string logoProvider
                                required property ListModel meters
                                objectName: "agentUsageMeterGrid"
                                Layout.fillWidth: true
                                columnSpacing: root.em * 0.4
                                rowSpacing: columnSpacing
                                readonly property real availableWidth: width > 0
                                    ? width
                                    : root.implicitWidth
                                columns: availableWidth >= root.em * 20.5 ? 2 : 1
                                uniformCellWidths: columns === 2

                                Repeater {
                                    model: grid.meters

                                    delegate: Loader {
                                        id: slot
                                        required property int index
                                        required property string heading
                                        required property real used
                                        required property real resetsAt
                                        required property real observedAt

                                        Layout.columnSpan: grid.meters?.count === 1 ? grid.columns : 1
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        Layout.preferredWidth: 1
                                        sourceComponent: UsageMeter {
                                            name: grid.name
                                            accent: grid.accent
                                            used: slot.used
                                            reset: slot.resetsAt
                                            observed: slot.observedAt
                                            showIdentity: slot.index === 0 || grid.columns === 1
                                            providerKey: grid.logoProvider
                                            providerLabel: provider.modelData.label
                                            windowLabel: slot.heading
                                            pinned: AgentUsage.preferred === provider.modelData.key
                                            // A pinned meter stays pinnable so it can always be unpinned.
                                            pinnable: AgentUsage.preferred === provider.modelData.key
                                                || provider.modelData.key !== "proxy" || provider.modelData.used >= 0
                                            onPinToggleRequested: root.togglePin(provider.modelData.key)
                                            onActiveFocusChanged: if (activeFocus) root.ensureVisible(this)
                                        }
                                    }
                                }
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: provider.statusDetail !== ""
                            textFormat: Text.PlainText
                            text: provider.modelData.label + " · " + provider.statusDetail
                            color: provider.modelData.errorText
                                ? root.shellPalette.error
                                : root.shellPalette.overSurfaceVariant
                            font.pixelSize: Styling.fontSize(-2)
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }

        RowLayout {
            id: footer
            Layout.fillWidth: true
            spacing: root.em * 0.5

            Flow {
                Layout.fillWidth: true
                spacing: root.em * 0.65

                Repeater {
                    model: AgentUsage.activeSources.find(source => source.key === "proxy")?.metrics ?? null

                    delegate: StyledText {
                        id: metric
                        required property string heading
                        required property string value
                        readonly property bool failed: heading.startsWith("Failed ")
                        text: value + (failed ? " failed" : heading.startsWith("Successful ") ? " OK" : " " + heading.toLowerCase())
                        textFormat: Text.PlainText
                        font.pixelSize: Styling.fontSize(-2)
                        color: failed && value !== "0" ? root.shellPalette.danger : root.shellPalette.overSurfaceVariant
                        HoverHandler { id: metricHover }
                        StyledToolTip {
                            show: metricHover.hovered
                            tooltipText: "CLIProxyAPI · " + metric.heading
                        }
                    }
                }
            }

            Button {
                id: refreshButton
                text: AgentUsage.refreshing ? "Refreshing…" : "Refresh"
                enabled: !AgentUsage.refreshing && AgentUsage.activeSources.length > 0
                padding: root.em * 0.35
                scale: pressed ? 0.96 : 1
                PressBehavior on scale { pressed: refreshButton.pressed }
                background: StyledRect {
                    variant: "focus"
                    backgroundOpacity: refreshButton.hovered || refreshButton.visualFocus ? 1 : 0
                    enableBorder: refreshButton.visualFocus
                }
                contentItem: StyledText {
                    text: refreshButton.text
                    font.pixelSize: Styling.fontSize(-1)
                    color: refreshButton.enabled ? root.shellPalette.primary : root.shellPalette.overSurfaceVariant
                }
                onClicked: AgentUsage.refresh(true)
            }

            Button {
                id: settingsButton
                text: "Settings"
                padding: root.em * 0.35
                scale: pressed ? 0.96 : 1
                PressBehavior on scale { pressed: settingsButton.pressed }
                background: StyledRect {
                    variant: "focus"
                    backgroundOpacity: settingsButton.hovered || settingsButton.visualFocus ? 1 : 0
                    enableBorder: settingsButton.visualFocus
                }
                contentItem: StyledText {
                    text: settingsButton.text
                    font.pixelSize: Styling.fontSize(-1)
                    color: root.shellPalette.primary
                }
                onClicked: root.openSettings()
            }
        }
    }
}
