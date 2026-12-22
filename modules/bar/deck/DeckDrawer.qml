pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.config
import qs.modules.bar.agentusage
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.modules.theme

// Every status action targets a page in the same anchored drawer.
FocusScope {
    id: root
    required property Item bar
    required property ShellScreen screen
    property bool isOpen: false
    property string mode: "controls"
    property string tab: ""
    property date currentDate: wallClock.date
    // -1 when the new page sits above the old one on the rail, 1 when below.
    property int pageDirection: 0
    readonly property bool bottomPosition: (Config.bar?.position ?? "top") === "bottom"
    readonly property Item hitbox: progress > 0.001 ? frame : null
    property real progress: isOpen ? 1 : 0
    readonly property bool sampling: isOpen && mode === "stats"
    readonly property real em: Styling.fontSize(0)
    readonly property real gap: em * 0.5
    readonly property list<string> pages: ["controls", "connections", "today", "alerts"]
        .concat(AgentUsage.enabled ? ["usage"] : [], ["stats", "wallpapers", "power"])
    readonly property real preferredWidth: em * 52
    readonly property real preferredHeight: em * 31
    readonly property bool compactRail: (Config.bar?.deckIconsOnly ?? false) || width < em * 40
    readonly property real railWidth: compactRail ? em * 3.4 : em * 10.5
    readonly property real pageWidth: width - gap * 3 - railWidth

    objectName: "deckDrawer"
    width: Math.max(0, Math.min(parent.width - em, preferredWidth))
    height: Math.max(0, Math.min(parent.height - root.bar.totalBarHeight - em * 2, preferredHeight))
    x: Math.max(em / 2, parent.width - width - em / 2)
    y: root.bottomPosition ? parent.height - root.bar.totalBarHeight - height - em / 2 : root.bar.totalBarHeight + em / 2
    visible: progress > 0.001
    z: 1000

    function pageLabel(page: string): string {
        return ({ controls: "Controls", connections: "Network", today: "Today", alerts: "Inbox", wallpapers: "Wallpapers", stats: "Resources", power: "Power", usage: "Usage" })[page] ?? "";
    }
    function pageIcon(page: string): string {
        return ({ controls: Icons.faders, connections: Icons.wifiHigh, today: Icons.clock, alerts: Icons.bell, wallpapers: Icons.wallpapers, stats: Icons.cpu, power: Icons.power, usage: Icons.gauge })[page] ?? Icons.faders;
    }
    Connections {
        target: AgentUsage
        function onEnabledChanged() {
            if (!AgentUsage.enabled && root.mode === "usage" && root.isOpen)
                root.close();
        }
    }

    function open(page: string): void {
        if (!root.bar.reveal) return;
        if (root.isOpen && root.mode !== page) root.leavePage();
        const before = root.pages.indexOf(root.mode);
        const after = root.pages.indexOf(page);
        root.pageDirection = root.isOpen && before >= 0 && after >= 0 ? Math.sign(after - before) : 0;
        root.mode = page;
        Visibilities.claimBarPopup(root);
        root.isOpen = true;
        Qt.callLater(() => {
            if (!root.isOpen) return;
            root.forceActiveFocus();
        });
    }
    function showPage(page: string): void {
        if (page === root.mode) return;
        root.open(page);
    }
    function cyclePage(step: int): void {
        const index = root.pages.indexOf(root.mode);
        if (index < 0) return;
        root.showPage(root.pages[(index + step + root.pages.length) % root.pages.length]);
    }
    function leavePage(): void {
        if (root.mode === "power") pageLoader.item?.cancelConfirmation();
        if (root.mode === "connections") pageLoader.item?.stopDiscovery();
    }
    function close(): void {
        root.leavePage();
        root.isOpen = false;
        Visibilities.releaseBarPopup(root);
    }
    function openSettings(page: string): void {
        root.close();
        GlobalShortcuts.toggleSettings(root.screen.name);
        GlobalStates.openSettings(page);
    }
    function executePower(action: string): void {
        root.close();
        if (action === "lock") LockscreenService.lock();
        else if (action === "logout") CompositorService.logout();
        else if (action === "suspend" || action === "hibernate" || action === "reboot" || action === "poweroff")
            Quickshell.execDetached(["systemctl", action]);
    }
    onIsOpenChanged: {
        if (isOpen) GlobalStates.dashboardPopupScreen = screen.name;
        else if (GlobalStates.dashboardPopupScreen === screen.name) GlobalStates.dashboardPopupScreen = "";
    }
    onSamplingChanged: {
        if (sampling) GlobalStates.systemMonitorPopupScreen = screen.name;
        else if (GlobalStates.systemMonitorPopupScreen === screen.name) GlobalStates.systemMonitorPopupScreen = "";
    }
    Component.onDestruction: {
        Visibilities.releaseBarPopup(root);
        if (GlobalStates.dashboardPopupScreen === screen.name) GlobalStates.dashboardPopupScreen = "";
        if (GlobalStates.systemMonitorPopupScreen === screen.name) GlobalStates.systemMonitorPopupScreen = "";
    }
    Behavior on progress {
        enabled: DeckMotion.enabled
        NumberAnimation {
            duration: root.isOpen ? DeckMotion.openDuration : DeckMotion.closeDuration
            easing.type: root.isOpen ? DeckMotion.openEasing : DeckMotion.closeEasing
        }
    }
    FocusGrab { active: root.isOpen; onCleared: root.close() }
    Keys.onEscapePressed: {
        if (root.mode === "power" && pageLoader.item?.armedAction) pageLoader.item.cancelConfirmation();
        else root.close();
    }
    // Ctrl+Tab walks the rail; plain arrows stay with the focused control.
    Keys.onPressed: event => {
        if (!(event.modifiers & Qt.ControlModifier)) return;
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_PageDown) root.cyclePage(1);
        else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_PageUp) root.cyclePage(-1);
        else return;
        event.accepted = true;
    }
    SystemClock { id: wallClock; precision: SystemClock.Minutes }

    Item {
        id: frame
        objectName: "deckDrawerFrame"
        width: parent.width
        // The surface unrolls from the bar along its rail.
        height: parent.height * Math.max(0, Math.min(1, root.progress))
        y: root.bottomPosition ? parent.height - height : 0
        clip: true
        StyledRect { anchors.fill: parent; variant: "popup"; radius: Styling.radius(0) }

        Item {
            id: contents
            x: root.gap
            y: (root.bottomPosition ? frame.height - root.height : 0) + root.gap
                + (root.bottomPosition ? 1 : -1) * (1 - root.progress) * root.em * DeckMotion.railTravel
            width: root.width - root.gap * 2
            height: root.height - root.gap * 2
            opacity: Math.max(0, Math.min(1, root.progress * 1.6 - 0.3))

            ColumnLayout {
                id: rail
                objectName: "deckPageRail"
                width: root.railWidth
                height: parent.height
                spacing: root.gap

                DeckCard {
                    objectName: "deckPageNavigation"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    order: -1
                    padding: root.em * 0.35
                    Item {
                        id: tabs
                        Layout.fillWidth: true
                        Layout.preferredHeight: tabColumn.implicitHeight
                        // itemAt() is not a tracked read; count re-evaluates this once the tabs exist.
                        readonly property Item current: tabRepeater.count > 0
                            ? tabRepeater.itemAt(Math.max(0, root.pages.indexOf(root.mode))) : null
                        StyledRect {
                            id: indicator
                            objectName: "deckRailIndicator"
                            width: parent.width
                            height: tabs.current?.height ?? 0
                            y: tabs.current?.y ?? 0
                            variant: "primary"
                            radius: Styling.radius(-6)
                            enableBorder: false
                            Behavior on y {
                                enabled: DeckMotion.enabled && root.progress > 0.99
                                NumberAnimation { duration: DeckMotion.detentDuration; easing.type: DeckMotion.detentEasing; easing.overshoot: DeckMotion.detentOvershoot }
                            }
                        }
                        ColumnLayout {
                            id: tabColumn
                            width: parent.width
                            spacing: root.em * 0.15
                            Repeater {
                                id: tabRepeater
                                model: root.pages
                                DeckAction {
                                    required property string modelData
                                    objectName: "deckPage-" + modelData
                                    kind: DeckAction.Tab
                                    Layout.fillWidth: true
                                    controlHeight: Math.min(root.em * 2.3, (rail.height - root.em * 4.2) / root.pages.length - tabColumn.spacing)
                                    glyph: root.pageIcon(modelData)
                                    label: root.compactRail ? "" : root.pageLabel(modelData)
                                    description: root.pageLabel(modelData)
                                    selected: root.mode === modelData
                                    onClicked: root.showPage(modelData)
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
                DeckCard {
                    Layout.fillWidth: true
                    order: -1
                    padding: root.em * 0.35
                    DeckAction {
                        objectName: "deckDashSettings"
                        Layout.fillWidth: true
                        glyph: Icons.gear
                        label: root.compactRail ? "" : "Settings"
                        description: "Shell settings"
                        onClicked: root.openSettings("shell")
                    }
                }
            }

            Item {
                id: pageHost
                x: rail.width + root.gap
                width: contents.width - x
                height: contents.height
                clip: true
                Loader {
                    id: pageLoader
                    objectName: "deckPageContent"
                    active: root.visible
                    width: parent.width
                    height: parent.height
                    transform: Translate { id: pageShift }
                    onLoaded: {
                        if (root.pageDirection === 0 || !DeckMotion.enabled) return;
                        pageShift.y = root.pageDirection * root.em * DeckMotion.pageTravel;
                        pageEntrance.restart();
                    }
                    sourceComponent: {
                        switch (root.mode) {
                        case "connections": return connections;
                        case "today": return today;
                        case "alerts": return inbox;
                        case "stats": return resources;
                        case "wallpapers": return wallpapers;
                        case "power": return power;
                        case "usage": return usage;
                        default: return controls;
                        }
                    }
                }
                NumberAnimation {
                    id: pageEntrance
                    target: pageShift
                    property: "y"
                    to: 0
                    duration: DeckMotion.pageDuration
                    easing.type: DeckMotion.travelEasing
                }
            }
        }
    }
    Component {
        id: controls
        ColumnLayout {
            spacing: root.gap
            DeckControls {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: apps.menu === null
                screen: root.screen
                pageWidth: root.pageWidth
                onSettingsRequested: page => root.openSettings(page)
                onMenuRequested: page => root.bar.openControlMenu(page)
            }
            DeckTray {
                id: apps
                Layout.fillWidth: true
                Layout.fillHeight: menu !== null
                visible: items.length > 0
                onActionTriggered: root.close()
            }
        }
    }
    Component { id: connections; DeckConnections { bluetooth: root.tab === "bluetooth"; onTabRequested: tab => root.bar.openControlMenu(tab); onSettingsRequested: page => root.openSettings(page) } }
    Component { id: today; DeckCalendar { today: root.currentDate } }
    Component { id: inbox; DeckInbox {} }
    Component { id: wallpapers; DeckWallpapers { screen: root.screen } }
    Component { id: resources; DeckResources {} }
    Component { id: power; DeckPower { onActionRequested: action => root.executePower(action) } }
    Component {
        id: usage
        DeckCard {
            AgentUsagePanel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                opened: root.isOpen
                screenName: root.screen.name
                onCloseRequested: root.close()
            }
        }
    }
}
