"""Exercise Deck's populated layout, custom controls, and action boundaries."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from tests.e2e.test_bar_text_runtime import install_fake_audio_nodes, install_fake_brightness_monitors

ROOT = Path(__file__).resolve().parents[2]
QML = r'''
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs.config
import qs.modules.bar
import qs.modules.services
import qs.modules.services.compositor
import qs.modules.theme
import qs.modules.widgets.launcher
import qs.modules.bar.deck
import qs.modules.globals

ShellRoot {
    id: shellRoot
    property string fixtureResponse: ""
    property list<string> fixtureArguments: ["State"]
    property bool fixtureBusy: false
    // Quickshell.env returns null for unset variables; the tray checks need both.
    readonly property string trayPython: Quickshell.env("DECK_TEST_PYTHON") ?? ""
    readonly property string trayFixture: Quickshell.env("DECK_TRAY_FIXTURE") ?? ""
    Process {
        command: [shellRoot.trayPython, shellRoot.trayFixture]
        running: shellRoot.trayPython !== ""
    }
    Process {
        id: trayQuery
        command: [shellRoot.trayPython, shellRoot.trayFixture].concat(fixtureArguments)
        stdout: StdioCollector { id: trayOutput }
        onExited: { fixtureResponse = trayOutput.text; fixtureBusy = false; }
    }
    CompositorState { id: compositorState }
    CompositorOutput { id: output; name: Quickshell.screens[0].name; focused: true }
    FloatingWindow {
        visible: true
        implicitWidth: 1280
        implicitHeight: 720
        Item {
            id: host
            width: 1280
            height: 720
            BarContent { id: content; anchors.fill: parent; screen: Quickshell.screens[0] }
            RunMenuHost { id: runMenu; anchors.fill: parent; screen: Quickshell.screens[0]; z: 200 }
        }
        TestCase {
            id: test
            name: "DeckRuntime"
            when: Config.initialLoadComplete
            property list<CompositorWorkspace> workspaces: []
            property list<CompositorWindow> windows: []
            property bool notificationActionRan: false
            function item(name) { return findChild(content, name) }
            function check(condition, message) {
                if (!condition) console.error("DECK_ASSERTION", message)
                verify(condition, message)
            }
            function click(name, button = Qt.LeftButton) {
                const drawer = item("deckDrawer")
                if (drawer?.isOpen) tryCompare(drawer, "progress", 1)
                // A page change lays out its controls on a later frame, so actionability is polled first.
                tryVerify(() => item(name)?.visible === true && item(name).width > 0, 2000)
                const target = item(name)
                check(target !== null && target.visible && target.width > 0, name + " is actionable")
                mouseClick(target, target.width / 2, target.height / 2, button)
            }
            function fixtureCall(args) {
                shellRoot.fixtureResponse = ""
                shellRoot.fixtureArguments = args
                shellRoot.fixtureBusy = true
                trayQuery.running = true
                tryCompare(shellRoot, "fixtureBusy", false, 5000)
                return shellRoot.fixtureResponse ? JSON.parse(shellRoot.fixtureResponse) : null
            }
            function workspaceFixtures(focusedId) {
                const component = Qt.createComponent("modules/services/compositor/CompositorWorkspace.qml")
                const items = []
                for (let index = 1; index <= 12; index++) {
                    const id = "ws" + index
                    items.push(component.createObject(test, {
                        id: id, idx: index, name: "Workspace " + index, isNamed: true,
                        output: output.name, active: index === 1, focused: id === focusedId,
                        activeWindowId: index === 1 ? "w1" : "", windows: index === 1 ? 8 : 0
                    }))
                }
                return items
            }
            function windowFixtures(focusedId, suffix) {
                const component = Qt.createComponent("modules/services/compositor/CompositorWindow.qml")
                const items = []
                for (let index = 1; index <= 8; index++) {
                    const id = "w" + index
                    items.push(component.createObject(test, {
                        id: id, appId: "org.kde.kate", title: "Document " + index + " — a long descriptive window title" + suffix,
                        output: output.name, workspaceId: "ws1", is_focused: id === focusedId
                    }))
                }
                return items
            }
            // Each publish creates new objects, as the backend does on every snapshot.
            function publishFixtures(focusedWindowId, focusedWorkspaceId, suffix) {
                workspaces = workspaceFixtures(focusedWorkspaceId)
                windows = windowFixtures(focusedWindowId, suffix)
                compositorState.workspaces = workspaces
                compositorState.windows = windows
            }
            // Cards land in sequence after their page opens; wait out the longest entrance before measuring.
            function waitForCardEntrance() {
                wait(DeckMotion.delayFor(DeckMotion.maximumStaggerSteps) + DeckMotion.cardDuration)
            }
            function fitsIn(name, containerName) {
                const target = item(name)
                const container = item(containerName)
                if (!target || !container || !target.visible || target.width <= 0) return false
                const origin = target.mapToItem(container, 0, 0)
                return origin.x >= -0.5 && origin.x + target.width <= container.width + 0.5
                    && origin.y >= -0.5 && origin.y + target.height <= container.height + 0.5
            }
            function initTestCase() {
                tryCompare(Icons, "fontReady", true, 3000)
                compare(Icons.font, "Phosphor-Bold")
                tryVerify(() => CompositorService.backend !== null)
                compositorState.outputs = [output]
                CompositorService.backend.state = compositorState
                publishFixtures("w1", "ws1", "")
                Config.bar.style = "deck"
                tryVerify(() => item("deckClock") !== null)
                Visibilities.registerDashboardController(output.name, item("deckSurface").parent)
                waitForRendering(content)
                const defaultPage = item("deckPage-controls")
                const indicator = item("deckRailIndicator")
                check(indicator.y === defaultPage.y && indicator.height === defaultPage.height, "rail indicator starts on the default page")
            }
            function init() {
                Visibilities.closeActiveBarPopup()
                host.width = 1280
                // A test that failed mid-focus-change must not leave the next one on another window.
                publishFixtures("w1", "ws1", "")
                compositorState.fullscreenOutputs = []
                compositorState.overviewOpen = false
                Config.bar.position = "top"
                Config.bar.use12hFormat = false
            }
            function test_compact_footprint_and_populated_geometry() {
                compare(content.barTargetHeight, 32)
                check(content.barTargetHeight + content.baseOuterMargin <= 40, "default reserved edge is at most 40px")
                for (const position of ["top", "bottom"]) {
                    Config.bar.position = position
                    for (const width of [360, 480, 640, 768, 1024, 1280, 1920]) {
                        host.width = width
                        for (const format of [false, true]) {
                            Config.bar.use12hFormat = format
                            // Geometry settles when the layout polishes, which happens before a frame is drawn.
                            waitForRendering(content)
                            const hitbox = content.barHitbox
                            check(hitbox.x >= 0 && hitbox.x + hitbox.width <= width, "bar fits horizontally at " + width)
                            check(hitbox.y >= 0 && hitbox.y + hitbox.height <= host.height, "bar fits vertically")
                            for (const name of ["deckNavigationZone", "deckStatusZone", "deckClock", "deckVolume"]) {
                                const target = item(name)
                                const left = target.mapToItem(content, 0, 0).x
                                check(left >= 0 && left + target.width <= width + 0.5, name + " fits at " + width)
                            }
                            const navigation = item("deckNavigationZone")
                            const status = item("deckStatusZone")
                            check(navigation.x + navigation.width <= status.x, "zones do not overlap")
                        }
                    }
                }
                console.log("DECK_FOOTPRINT_PASSED")
            }

            function test_agent_usage_page() {
                const settings = Config.bar.agentUsage
                const providers = [...settings.providers]
                const drawer = item("deckDrawer")
                try {
                    settings.providers = []
                    for (const position of ["top", "bottom"]) {
                        Config.bar.position = position
                        settings.enabled = true
                        click("agentUsageButton")
                        tryCompare(drawer, "isOpen", true)
                        compare(drawer.mode, "usage")
                        tryVerify(() => item("agentUsagePanel")?.opened ?? false)
                        compare(item("deckPageRail").visible, true)
                        verify(item("deckPage-usage").selected)
                        settings.enabled = false
                        tryCompare(drawer, "isOpen", false)
                        tryCompare(item("agentUsageButton"), "visible", false)
                    }
                } finally {
                    settings.enabled = false
                    settings.providers = providers
                    Config.bar.position = "top"
                }
                console.log("DECK_AGENT_USAGE_PASSED")
            }
            function test_local_icons() {
                for (const remote of ["https://example.invalid/icon", "HTTP://example.invalid/icon",
                        "//example.invalid/icon", "file://example.invalid/icon", "ftp://example.invalid/icon"])
                    compare(DeckActions.iconSource(remote), "")
                compare(DeckActions.iconSource("/tmp/App Icon.png"), "file:///tmp/App%20Icon.png")
                for (const local of ["file:///tmp/app.png", "image://icon/app", "image://qsimage/12/1", "qrc:/app.png"])
                    compare(DeckActions.iconSource(local), local)
                compare(DeckActions.iconSource("folder"), Quickshell.iconPath("folder", true))
                console.log("DECK_LOCAL_ICONS_PASSED")
            }
            function test_static_weather() {
                const duration = Config.theme.animDuration
                const available = WeatherService.dataAvailable
                try {
                    Config.theme.animDuration = 0
                    WeatherService.dataAvailable = true
                    GlobalShortcuts.run("today")
                    tryVerify(() => item("deckWeatherScene")?.visible === true)
                    waitForRendering(content)
                    const sky = item("deckWeatherScene")
                    const body = sky.celestialBodyItem
                    check(!sky.animationsEnabled, "Today respects disabled motion")
                    body.progress = 0
                    const start = body.x
                    body.progress = 0.5
                    check(body.x !== start && body.x === body.posX, "sun snaps to its position without animation")
                    item("deckDrawer").close()
                    console.log("DECK_STATIC_WEATHER_PASSED")
                } finally {
                    WeatherService.dataAvailable = available
                    Config.theme.animDuration = duration
                }
            }
            function test_large_calendar_and_task_pills() {
                const font = Config.theme.fontSize
                try {
                    host.width = 1024
                    Config.theme.fontSize = 32
                    GlobalShortcuts.run("today")
                    const drawer = item("deckDrawer")
                    tryCompare(drawer, "progress", 1)
                    drawer.currentDate = new Date(2025, 2, 31)
                    waitForCardEntrance()
                    compare(item("deckCalendar").rowCount, 6)
                    check(fitsIn("deckCalendarDay-31", "deckCalendar"), "sixth week fits at 1024x720 and 32px")
                    drawer.close()
                } finally {
                    Config.theme.fontSize = font
                    host.width = 1280
                }
                compositorState.windows = windows.slice(0, 2)
                windows[0].title = "Edit"
                windows[1].title = "Chat"
                waitForRendering(content)
                const first = item("deckTask-w1")
                const second = item("deckTask-w2")
                check(first.width < Styling.fontSize(0) * 10, "short titles use compact pills")
                check(second.x > first.x + first.width, "window pills have a gap")
                check(second.mapToItem(content, second.width, 0).x + first.width < item("deckStatusZone").mapToItem(content, 0, 0).x, "unused bar space stays empty")
                console.log("DECK_PILLS_PASSED")
            }
            function test_task_flyout_geometry() {
                const drawer = item("deckDrawer")
                for (const edge of ["top", "bottom"]) {
                    Config.bar.position = edge
                    for (const width of [360, 640, 1280]) {
                        host.width = width
                        for (const route of ["controls", "connections", "today", "alerts", "tray", "power", "wallpapers", "stats", "media"]) {
                            GlobalShortcuts.run(route)
                            tryCompare(drawer, "isOpen", true)
                            tryCompare(drawer, "progress", 1)
                            tryVerify(() => Math.abs(drawer.width - Math.min(host.width - Styling.fontSize(0), drawer.preferredWidth)) < 1)
                            tryVerify(() => Math.abs(drawer.height - Math.min(host.height - content.barTargetHeight - content.baseOuterMargin - Styling.fontSize(0) * 2, drawer.preferredHeight)) < 6)
                            check(drawer.x >= 0 && drawer.x + drawer.width <= host.width + 1, route + " stays within output")
                            check(drawer.y >= 0 && drawer.y + drawer.height <= host.height + 1, route + " fits above or below bar")
                            check(item("deckPageRail").visible, route + " keeps the shared rail")
                            compare(item("deckWindowSearch"), null)
                            GlobalShortcuts.run(route)
                            tryCompare(drawer, "isOpen", false)
                        }
                    }
                }
                host.width = 1280
                GlobalShortcuts.run("connections")
                tryCompare(drawer, "progress", 1)
                const dashWidth = drawer.width
                const dashX = drawer.x
                click("deckPage-today")
                check(drawer.isOpen && drawer.mode === "today", "rail switches pages without closing")
                wait(Math.max(50, DeckMotion.resizeDuration))
                compare(drawer.width, dashWidth)
                compare(drawer.x, dashX)
                const indicator = item("deckRailIndicator")
                tryVerify(() => Math.abs(indicator.y - item("deckPage-today").y) < 1, 2000, "rail indicator settles on the selected page")
                check(item("deckTodayDate").height < drawer.height / 3, "date stays compact")
                check(item("deckMonth").width < drawer.pageWidth * 0.7, "calendar stays beside the weather")
                check(item("deckTodayWeather").height > drawer.height / 2, "weather scene has space below the date")
                const railWidth = drawer.railWidth
                const skyWidth = item("deckTodayWeather").width
                Config.bar.deckIconsOnly = true
                tryCompare(item("deckPage-today"), "label", "")
                check(drawer.railWidth < railWidth, "icon rail frees page width")
                compare(item("deckPage-today").Accessible.name, "Today")
                waitForRendering(content)
                check(Math.abs(item("deckTodayWeather").width - skyWidth) < 2, "weather width is independent of rail labels")
                Config.bar.deckIconsOnly = false
                tryCompare(item("deckPage-today"), "label", "Today")
                const lastDay = item("deckCalendarDay-" + item("deckCalendar").daysInMonth)
                check(lastDay.mapToItem(drawer, 0, lastDay.height).y <= drawer.height, "last calendar week is visible")
                for (const card of ["deckTodayDate", "deckTodayWeather", "deckMonth"])
                    check(item(card) !== null && item(card).visible, card + " is its own card")
                drawer.forceActiveFocus()
                keyClick(Qt.Key_Tab, Qt.ControlModifier)
                compare(drawer.mode, "alerts")
                keyClick(Qt.Key_Backtab, Qt.ControlModifier | Qt.ShiftModifier)
                compare(drawer.mode, "today")
                GlobalShortcuts.run("power")
                tryCompare(drawer, "mode", "power")
                compare(drawer.width, dashWidth)
                compare(drawer.x, dashX)
                check(item("deckPageRail").visible && item("deckPage-power").selected, "power keeps the shared rail")
                GlobalShortcuts.run("power")
                tryCompare(drawer, "isOpen", false)
                click("deckMenu")
                tryCompare(drawer, "mode", "controls")
                for (const [button, page] of [["deckNetwork", "connections"], ["deckVolume", "controls"], ["deckInbox", "alerts"], [item("deckBattery").visible ? "deckBattery" : "deckPowerTrigger", "power"], ["deckClock", "today"]]) {
                    click(button)
                    tryCompare(drawer, "mode", page)
                    verify(item("deckPage-" + page).selected)
                    compare(drawer.progress, 1)
                    compare(drawer.width, dashWidth)
                    compare(drawer.x, dashX)
                }
                click("deckMenu")
                tryCompare(drawer, "isOpen", false)
                const busyPips = item("deckWorkspace-ws1-pips")
                check(busyPips.visible && busyPips.children.length >= 4, "workspace occupancy pips stay in the bar")
                console.log("DECK_REFINEMENT_PASSED")
            }
            function test_connection_groups() {
                const component = Qt.createComponent("modules/services/WifiAccessPoint.qml")
                const nodes = []
                for (let index = 0; index < 31; index++)
                    nodes.push(component.createObject(test, {lastIpcObject: {ssid: "Network " + index, active: index === 0}}))
                for (const node of nodes) NetworkService.wifiNetworks.push(node)
                GlobalShortcuts.run("connections")
                const drawer = item("deckDrawer")
                tryCompare(drawer, "progress", 1)
                waitForCardEntrance()
                const currentGroup = item("deckConnectedNetworks")
                const availableGroup = item("deckAvailableNetworks")
                compare(currentGroup.networks.length, 1)
                compare(availableGroup.networks.length, 30)
                const list = item("deckNetworkList")
                const viewport = list.contentItem
                tryVerify(() => viewport.contentHeight > viewport.height)
                const toolbar = item("deckConnectionToolbar")
                const toolbarY = toolbar.mapToItem(drawer, 0, 0).y
                const currentY = currentGroup.mapToItem(drawer, 0, 0).y
                const popupHeight = drawer.height
                const row = item("deckNetwork-Network 1")
                mouseWheel(row, row.width / 2, row.height / 2, 0, -480)
                tryVerify(() => viewport.contentY > 0, 2000, "wheel over an SSID scrolls only the list")
                compare(toolbar.mapToItem(drawer, 0, 0).y, toolbarY)
                compare(currentGroup.mapToItem(drawer, 0, 0).y, currentY)
                compare(drawer.height, popupHeight)
                nodes[30].askingPassword = true
                const password = item("deckPassword-Network 30")
                tryVerify(() => password.activeFocus)
                tryVerify(() => password.mapToItem(list, 0, password.height).y <= list.height + 1, 2000, "password stays in list viewport")
                password.text = "fixture value"
                keyClick(Qt.Key_Escape)
                compare(password.text, "")
                nodes[0].active = false
                tryCompare(currentGroup, "visible", false)
                compare(availableGroup.networks.length, 31)
                click("deckConnectionBluetooth")
                check(!currentGroup.visible, "Wi-Fi groups hide on Bluetooth tab")
                compare(drawer.tab, "bluetooth")
                GlobalShortcuts.run("wifi")
                check(drawer.isOpen && drawer.tab === "wifi", "IPC switches the manually chosen Bluetooth tab back to Wi-Fi")
                click("deckConnectionWifi")
                check(drawer.isOpen, "selected tab stays open")
                drawer.close()
                NetworkService.wifiNetworks.splice(0, NetworkService.wifiNetworks.length)
                for (const node of nodes) node.destroy()
                console.log("DECK_NETWORK_PASSED")
            }
            function test_deck_launcher() {
                const screenState = Visibilities.getForScreen(output.name)
                screenState.launcher = true
                const launcher = findChild(runMenu, "deckLauncher")
                check(launcher !== null, "Deck replaces the generic run menu")
                tryCompare(launcher, "progress", 1)
                const frame = findChild(runMenu, "deckLauncherFrame")
                check(frame.x < Styling.fontSize(0) && frame.y >= runMenu.barClearance - 1, "launcher unrolls under the launcher button")
                check(runMenu.hitbox === frame, "launcher frame receives input")
                tryVerify(() => findChild(runMenu, "deckLauncherInput").activeFocus)
                const list = findChild(runMenu, "deckLauncherList")
                tryVerify(() => list.count > 1)
                keyClick(Qt.Key_Down)
                compare(list.currentIndex, 1)
                compare(list.currentItem.name, launcher.resultsModel[1].name)
                verify(list.currentItem.current)
                keyClick(Qt.Key_Up)
                compare(list.currentIndex, 0)
                compare(findChild(runMenu, "deckLauncherProjects"), null)
                compare(findChild(runMenu, "deckLauncherApps"), null)
                keyClick(Qt.Key_Tab)
                compare(GlobalStates.launcherMode, "apps")
                screenState.launcher = false
                tryCompare(launcher, "progress", 0)
                compare(runMenu.hitbox, null)
                console.log("DECK_LAUNCHER_PASSED")
            }
            function test_window_and_workspace_actions() {
                windows[0].title = "Editor"
                waitForRendering(content)
                const task = item("deckTask-w1")
                const icon = item("deckTask-w1-artwork").visible ? item("deckTask-w1-artwork") : item("deckTask-w1-glyph")
                const label = item("deckTask-w1-label")
                const start = icon.mapToItem(task, 0, 0).x
                const end = label.mapToItem(task, label.width, 0).x
                check(Math.abs(start - (task.width - end)) <= 2, "task icon and title share a centered group")
                check(Math.abs(icon.mapToItem(task, 0, icon.height / 2).y - task.height / 2) <= 1, "task icon is vertically centered")
                const metrics = Qt.createQmlObject('import QtQuick; TextMetrics {}', test)
                metrics.font = label.font
                metrics.text = label.text
                metrics.renderType = label.renderType
                const ink = metrics.tightBoundingRect
                const center = label.mapToItem(task, 0, label.baselineOffset + ink.y + ink.height / 2)
                check(Math.abs(center.y - task.height / 2) <= 1, "painted task text is centered")
                metrics.destroy()
                click("deckTask-w1")
                compare(CompositorService.backend.lastAction, "focus:w1")
                click("deckTask-w1", Qt.MiddleButton)
                compare(CompositorService.backend.lastAction, "close:w1")
                click("deckWorkspace-ws2")
                compare(CompositorService.backend.lastAction, "workspace:ws2")
                const workspace = item("deckWorkspace-ws1")
                const empty = item("deckWorkspace-ws2")
                compare(workspace.label, workspace.displayName)
                compare(workspace.background.variant, "primary")
                compare(empty.ink, workspace.shellPalette.overSurfaceVariant)
                workspace.workspace.active = false
                empty.workspace.active = true
                compare(workspace.ink, workspace.shellPalette.secondary)
                tryCompare(workspace.background, "backgroundOpacity", 0)
                compare(empty.label, empty.workspace.name)
                compare(empty.ink, Styling.srItem("primary", empty.shellPalette))
                compare(empty.background.variant, "primary")
                empty.workspace.active = false
                workspace.workspace.active = true
                mouseWheel(workspace, workspace.width / 2, workspace.height / 2, 0, -120)
                compare(CompositorService.backend.lastAction, "adjacent:1")
                GlobalShortcuts.run("dashboard")
                const drawer = item("deckDrawer")
                tryCompare(drawer, "isOpen", true)
                GlobalShortcuts.run("windows")
                check(!drawer.isOpen, "overview releases the flyout grab")
                compare(CompositorService.backend.lastAction, "overview")
                // The overview is compositor-owned, so it works without a registered bar controller.
                const controller = item("deckSurface").parent
                Visibilities.unregisterDashboardController(output.name, controller)
                CompositorService.backend.lastAction = ""
                GlobalShortcuts.run("windows")
                compare(CompositorService.backend.lastAction, "overview")
                Visibilities.registerDashboardController(output.name, controller)
                CompositorService.backend.supportsOverview = false
                check(!CompositorService.toggleOverview(), "unsupported compositor rejects overview explicitly")
                CompositorService.backend.supportsOverview = true
                console.log("DECK_ACTIONS_PASSED")
            }
            function test_drawer_routes_keyboard_and_dismissal() {
                const drawer = item("deckDrawer")
                for (const mode of ["sound", "mic", "wifi", "bluetooth", "battery", "media", "calendar", "alerts"]) {
                    GlobalShortcuts.run(mode)
                    tryCompare(drawer, "isOpen", true)
                    check(content.keyboardInputActive, "drawer owns keyboard input")
                    check(Visibilities.activeBarPopup === drawer, "drawer uses shared popup ownership")
                    GlobalShortcuts.run(mode)
                    tryCompare(drawer, "isOpen", false)
                }
                GlobalShortcuts.run("sound")
                GlobalShortcuts.run("mic")
                check(!drawer.isOpen, "aliases of the same sound flyout toggle closed")
                GlobalShortcuts.run("wifi")
                GlobalShortcuts.run("bluetooth")
                check(drawer.isOpen && drawer.tab === "bluetooth", "connection route switches without closing")
                GlobalShortcuts.run("today")
                tryVerify(() => item("deckCalendar") !== null)
                drawer.currentDate = new Date(2024, 1, 29, 23, 59)
                const calendar = item("deckCalendar")
                compare(calendar.daysInMonth, 29)
                drawer.currentDate = new Date(2024, 2, 1, 0, 1)
                check(item("deckCalendar") === calendar, "rollover keeps the same calendar page loaded")
                compare(calendar.today.getDate(), 1)
                compare(calendar.month.getMonth(), 2)
                compare(calendar.daysInMonth, 31)
                calendar.monthOffset = -1
                click("deckCalendarToday")
                compare(calendar.month.getMonth(), 2)
                drawer.forceActiveFocus()
                keyClick(Qt.Key_Escape)
                tryCompare(drawer, "isOpen", false)
                GlobalShortcuts.run("dashboard")
                FocusGrabManager.clearTopGrab()
                tryCompare(drawer, "isOpen", false)
                check(!content.keyboardInputActive, "closing releases keyboard")
                console.log("DECK_ROUTES_PASSED")
            }
            function test_custom_audio_faders_and_notifications() {
                const wasMuted = Audio.sink.audio.muted
                click("deckVolume", Qt.RightButton)
                check(Audio.sink.audio.muted === !wasMuted, "right-click mutes output")
                const volume = Audio.sink.audio.volume
                const trigger = item("deckVolume")
                mouseWheel(trigger, trigger.width / 2, trigger.height / 2, 0, 120)
                tryVerify(() => Audio.sink.audio.volume > volume, 2000, "bar volume wheel changes output")
                click("deckVolume")
                tryVerify(() => item("deckOutput-slider") !== null)
                tryCompare(item("deckDrawer"), "progress", 1)
                check(!item("deckDisplay-mute").visible && !item("deckDisplay-mute").enabled,
                    "brightness does not expose a nonfunctional mute button")
                check(item("deckDisplay-icon").visible, "brightness retains a passive icon")
                check(item("deckMediaSeek-mute") === null, "playback does not expose a nonfunctional mute button")
                const slider = item("deckOutput-slider")
                check(slider.orientation === Qt.Vertical && slider.height > slider.width * 2,
                    "output is a vertical channel fader " + slider.width + "x" + slider.height)
                for (const channel of ["deckOutput", "deckInput", "deckDisplay"]) {
                    const strip = item(channel + "-slider").mapToItem(item("deckDrawer"), 0, 0)
                    check(strip.y >= 0 && strip.y + item(channel + "-slider").height <= item("deckDrawer").height, channel + " fits in the fixed drawer")
                }
                const devices = item("deckOutputDevices")
                const faderHeight = slider.height
                const section = item("deckDeviceSection")
                const initialHeight = section.height
                const extraRows = Qt.createQmlObject('import QtQuick; Item { implicitHeight: 800 }', devices.contentChildren[0])
                tryVerify(() => section.height > initialHeight && devices.contentHeight > devices.height)
                compare(slider.height, faderHeight)
                extraRows.destroy()
                tryCompare(section, "height", initialHeight)
                compare(slider.height, faderHeight)
                const before = Audio.sink.audio.volume
                mouseWheel(slider, slider.width / 2, slider.height / 2, 0, -120)
                tryVerify(() => Audio.sink.audio.volume < before, 2000, "custom fader wheel changes output")
                click("deckInput-mute")
                check(Audio.source.audio.muted, "microphone mute changes input state")
                const dnd = Notifications.silent
                GlobalShortcuts.run("alerts")
                tryVerify(() => item("deckInboxDnd") !== null)
                click("deckInboxDnd")
                check(Notifications.silent === !dnd, "inbox toggles do not disturb")
                const notification = Notifications.notifyInternal({
                    appName: "Deck fixture", summary: "Build complete", body: "A fixture notification", popup: false,
                    actions: [{identifier: "open", text: "Open build"}],
                    actionHandlers: {open: () => { test.notificationActionRan = true; }}
                })
                tryVerify(() => item("deckNoticeAction-" + notification.id + "-open") !== null)
                click("deckNoticeAction-" + notification.id + "-open")
                tryCompare(test, "notificationActionRan", true)
                const dismissible = Notifications.notifyInternal({summary: "Dismiss fixture", popup: false})
                tryVerify(() => item("deckNoticeDismiss-" + dismissible.id) !== null)
                const dismissId = dismissible.id
                click("deckNoticeDismiss-" + dismissId)
                tryVerify(() => !Notifications.list.some(notice => notice.id === dismissId), 1500, "inbox dismissal removes the actual notification after its exit")
                console.log("DECK_CONTROLS_PASSED")
            }
            function test_narrow_output_keeps_controls_reachable() {
                const drawer = item("deckDrawer")
                // 360 and 480 stack the rack under the levels; 560 and 640 keep them side by side.
                for (const width of [360, 480, 560, 640]) {
                    host.width = width
                    GlobalShortcuts.run("controls")
                    tryCompare(drawer, "progress", 1)
                    waitForCardEntrance()
                    check(fitsIn("deckPageNavigation", "deckDrawerFrame"), "page rail stays inside the dash at " + width)
                    for (const name of ["deckChannels", "deckOutput", "deckInput", "deckDisplay", "deckQuickToggles",
                            "deckToggleWifi", "deckToggleDnd", "deckDeviceSection", "deckOutputDevices"])
                        check(fitsIn(name, "deckPageContent"), name + " stays inside the page at " + width)
                    const outputCard = item("deckOutputCard")
                    const outputSlider = item("deckOutput-slider")
                    const cx = outputSlider.mapToItem(outputCard, outputSlider.width / 2, 0).x
                    check(Math.abs(cx - outputCard.width / 2) <= 1, "output centered in its card")
                    const channels = item("deckChannels")
                    const rack = item("deckRack")
                    const levels = channels.mapToItem(item("deckPageContent"), 0, 0)
                    const stack = rack.mapToItem(item("deckPageContent"), 0, 0)
                    check(levels.x + channels.width <= stack.x + 0.5 || stack.y >= levels.y + channels.height - 0.5,
                        "levels and rack do not overlap at " + width)
                    GlobalShortcuts.run("controls")
                    tryCompare(drawer, "isOpen", false)
                }
                console.log("DECK_NARROW_PASSED")
            }
            function test_compositor_focus_releases_drawer() {
                const drawer = item("deckDrawer")
                GlobalShortcuts.run("controls")
                tryCompare(drawer, "isOpen", true)
                // Same focused ids on rebuilt objects must not dismiss the drawer.
                publishFixtures("w1", "ws1", " (retitled)")
                wait(50)
                check(drawer.isOpen, "a rebuilt snapshot with the same focus keeps the drawer open")
                // Niri reports no focused window while the drawer itself holds the keyboard.
                publishFixtures("", "ws1", " (retitled)")
                wait(50)
                check(drawer.isOpen, "no focused window, as when the drawer holds the keyboard, keeps it open")
                publishFixtures("w2", "ws1", " (retitled)")
                tryCompare(drawer, "isOpen", false)
                check(Visibilities.activeBarPopup === null, "a focused window change releases popup ownership")
                GlobalShortcuts.run("controls")
                tryCompare(drawer, "isOpen", true)
                publishFixtures("w2", "ws2", " (retitled)")
                tryCompare(drawer, "isOpen", false)
                check(Visibilities.activeBarPopup === null, "a workspace change releases popup ownership")
                publishFixtures("w1", "ws1", "")
                console.log("DECK_FOCUS_PASSED")
            }
            function test_frequent_apps_follow_usage() {
                const screenState = Visibilities.getForScreen(output.name)
                const apps = AppSearch.getAllApps()
                check(apps.length > 1, "launcher has at least two applications to rank")
                const launcher = findChild(runMenu, "deckLauncher")
                const used = apps[apps.length - 1]
                screenState.launcher = true
                tryCompare(launcher, "progress", 1)
                // The same record launchApp writes before it runs the application.
                UsageTracker.recordUsage(used.id)
                screenState.launcher = false
                tryCompare(launcher, "progress", 0)
                screenState.launcher = true
                tryCompare(launcher, "progress", 1)
                compare(AppSearch.getAllApps()[0].id, used.id)
                compare(launcher.frequent[0].id, used.id)
                // Usage that loads while the launcher is open reorders Frequent without a reopen.
                const saved = apps[apps.length - 2]
                const loaded = {}
                for (const app of apps.slice(0, 3))
                    loaded[app.id] = { count: 1, lastUsed: Date.now() }
                loaded[saved.id] = { count: 9, lastUsed: Date.now() }
                UsageTracker.usageData = loaded
                UsageTracker.usageDataReady()
                compare(launcher.frequent[0].id, saved.id)
                const tile = findChild(runMenu, "deckLauncherFrequent-" + saved.id)
                tryVerify(() => tile.width > 0 && tile.mapToItem(runMenu, 0, 0).y > findChild(runMenu, "deckLauncherInput").mapToItem(runMenu, 0, 0).y)
                mouseMove(tile, tile.width / 2, tile.height / 2)
                tryCompare(tile, "hovered", true)
                wait(Motion.hoverDuration + 50)
                const shot = grabImage(runMenu)
                const pos = tile.mapToItem(runMenu, 0, 0)
                function pixel(x, y) { return shot.pixel(Math.round(pos.x + x), Math.round(pos.y + y)) }
                function hasInk(from, to) {
                    for (let y = Math.floor(tile.height * from); y < tile.height * to; ++y) {
                        const background = pixel(Math.floor(tile.width * 0.1), y)
                        for (let x = Math.floor(tile.width * 0.25); x < tile.width * 0.75; ++x) {
                            if (!Qt.colorEqual(pixel(x, y), background))
                                return true
                        }
                    }
                    return false
                }
                check(hasInk(0.15, 0.55), "hover preserves the app icon")
                check(hasInk(0.7, 0.92), "hover preserves the app name")
                keyClick(Qt.Key_Tab)
                keyClick(Qt.Key_Backtab)
                verify(findChild(runMenu, "deckLauncherInput").activeFocus)
                UsageTracker.usageData = {}
                screenState.launcher = false
                tryCompare(launcher, "progress", 0)
                console.log("DECK_FREQUENT_PASSED")
            }
            function test_battery_row() {
                GlobalShortcuts.run("power")
                const drawer = item("deckDrawer")
                tryCompare(drawer, "progress", 1)
                const card = item("deckBatteryCharge")
                // Exercise the layout on hosts without a battery as well.
                card.visible = true
                const track = item("deckChargeTrack")
                const percent = item("deckChargePercent")
                const status = item("deckChargeStatus")
                for (const width of [360, 1280]) {
                    host.width = width
                    waitForCardEntrance()
                    check(track.width > 0 && percent.x + percent.width <= track.x
                        && track.x + track.width <= status.x, "charge track sits between percentage and status")
                    for (const label of [percent, status])
                        check(Math.abs(label.y + label.height / 2 - track.y - track.height / 2) <= 1,
                            "battery readouts share the track centerline")
                }
                drawer.close()
                tryCompare(drawer, "progress", 0)
                console.log("DECK_BATTERY_PASSED")
            }
            function test_power_confirmation() {
                GlobalShortcuts.run("power")
                const drawer = item("deckDrawer")
                tryCompare(drawer, "progress", 1)
                compare(item("deckPage-battery"), null)
                check(!item("deckPowerCancel"), "no confirmation prompt before an action is armed")
                const restart = item("deckPower-reboot")
                const restartY = restart.mapToItem(host, 0, 0).y
                click("deckPower-reboot")
                compare(restart.mapToItem(host, 0, 0).y, restartY)
                check(item("deckPower-reboot").label === "Restart?", "restart arms without executing")
                check(item("deckPowerCancel").visible, "armed action can be cancelled")
                click("deckPowerCancel")
                compare(item("deckPower-reboot").label, "Restart")
                click("deckPower-poweroff")
                GlobalShortcuts.run("power")
                GlobalShortcuts.run("power")
                tryCompare(drawer, "progress", 1)
                compare(item("deckPower-poweroff").label, "Shut down")
                click("deckPower-logout")
                tryCompare(item("deckPower-logout"), "label", "Log out", 4000)
                console.log("DECK_POWER_PASSED")
            }
            function test_real_tray_menu_dispatch_and_removal() {
                if (shellRoot.trayPython === "") { console.log("DECK_TRAY_SKIPPED"); return; }
                tryVerify(() => SystemTray.items.values.length === 2, 5000)
                GlobalShortcuts.run("dashboard")
                tryCompare(item("deckDrawer"), "progress", 1)
                compare(item("deckDrawer").mode, "controls")
                compare(item("deckPage-tray"), null)
                compare(item("deckPage-battery"), null)
                compare(item("deckTray"), null)
                tryVerify(() => item("deckTrayItem-test-0") !== null)
                click("deckTrayItem-test-0")
                tryCompare(item("deckDrawer"), "isOpen", false)
                const events = fixtureCall(["State"]).events
                check(events.length === 1 && events[0].activate === true, "tray activation reaches real service")
                GlobalShortcuts.run("dashboard")
                tryCompare(item("deckDrawer"), "progress", 1)
                click("deckTrayItem-test-0", Qt.RightButton)
                tryVerify(() => item("deckTrayMenu-Unavailable action") !== null)
                check(!item("deckTrayMenu-Unavailable action").enabled, "disabled menu action stays disabled")
                click("deckTrayBack")
                tryVerify(() => item("deckTrayStrip").visible)
                click("deckTrayItem-test-1")
                tryVerify(() => item("deckTrayMenu-More actions") !== null)
                click("deckTrayMenu-More actions")
                tryVerify(() => item("deckTrayMenu-Nested action") !== null)
                click("deckTrayMenu-Nested action")
                tryCompare(item("deckDrawer"), "isOpen", false)
                check(fixtureCall(["State"]).events.some(event => event.item === "test-1" && event.menu === 3), "nested menu dispatch reaches real app")
                GlobalShortcuts.run("dashboard")
                tryCompare(item("deckDrawer"), "progress", 1)
                click("deckTrayItem-test-1")
                fixtureCall(["SetCount", "0"])
                tryVerify(() => SystemTray.items.values.length === 0)
                check(item("deckTrayBack") === null || !item("deckTrayBack").visible, "removal resets stale tray menu")
                fixtureCall(["SetCount", "2"])
                tryVerify(() => item("deckTrayItem-test-0") !== null)
                console.log("DECK_TRAY_PASSED")
            }
            function test_hidden_input_and_no_idle_sampling() {
                const drawer = item("deckDrawer")
                GlobalShortcuts.run("stats")
                tryCompare(drawer, "isOpen", true)
                check(drawer.sampling, "resource sampling starts for resource page")
                waitForCardEntrance()
                const download = item("deckDownload")
                const graph = item("deckDownload-chart")
                const graphWidth = graph.width
                verify(graphWidth > 0)
                for (const rate of [0, 999, 1024, 1024 * 1024 * 1234]) {
                    download.speed = rate
                    waitForRendering(content)
                    compare(graph.width, graphWidth)
                    compare(item("deckUpload-chart").width, graphWidth)
                }
                GlobalShortcuts.run("controls")
                check(!drawer.sampling, "resource sampling stops on page switch")
                compositorState.fullscreenOutputs = [output.name]
                tryCompare(drawer, "isOpen", false)
                compare(content.barHitbox.width, 0)
                compare(content.barHitbox.height, 0)
                compositorState.fullscreenOutputs = []
                tryVerify(() => content.barHitbox.width > 0)
                compositorState.overviewOpen = true
                compare(content.barHitbox.width, 0)
                compositorState.overviewOpen = false
                tryVerify(() => content.barHitbox.width > 0)
                console.log("DECK_HIDDEN_PASSED")
            }
            function cleanupTestCase() { CompositorService.backend.state = null; Qt.quit() }
        }
    }
    Timer { interval: 60000; running: true; onTriggered: { console.error("DECK_TIMEOUT"); Qt.quit() } }
}
'''
BACKEND = '''import QtQuick
CompositorBackend {
    id: root
    ready: true
    supportsOverview: true
    function toggleOverview(): void { lastAction = "overview" }
    property string lastAction: ""
    function focusWindow(id: string): void { lastAction = "focus:" + id }
    function closeWindow(id: string): void { lastAction = "close:" + id }
    function focusWorkspace(id: string): void { lastAction = "workspace:" + id }
    function focusAdjacentWorkspace(output: string, direction: int): void { lastAction = "adjacent:" + direction }
    function moveWindowToWorkspace(window: string, workspace: string, follow: bool): void {
        lastAction = "move:" + window + ":" + workspace + ":" + follow
    }
}
'''

@unittest.skipUnless(shutil.which("qs"), "Quickshell is required")
class DeckRuntimeTests(unittest.TestCase):
    def test_populated_layout_and_interactions(self):
        with tempfile.TemporaryDirectory(prefix="nonchalant-deck-") as directory:
            fixture = Path(directory)
            for name in ("config", "assets", "scripts", "version"):
                (fixture / name).symlink_to(ROOT / name, target_is_directory=(ROOT / name).is_dir())
            modules = fixture / "modules"
            modules.mkdir()
            for source in (ROOT / "modules").iterdir():
                if source.name != "services":
                    (modules / source.name).symlink_to(source, target_is_directory=source.is_dir())
            shutil.copytree(ROOT / "modules/services", modules / "services")
            (modules / "services/compositor/NiriBackend.qml").write_text(BACKEND)
            # The network test owns its AP list. The 2.5 s nmcli poll otherwise
            # replaces it mid-scroll on the isolated bus.
            network = modules / "services/NetworkService.qml"
            source = network.read_text()
            self.assertIn("updateDebouncer.restart();", source)
            network.write_text(source.replace("updateDebouncer.restart();", "return;"))
            install_fake_audio_nodes(modules / "services/Audio.qml")
            install_fake_brightness_monitors(modules / "services/Brightness.qml")
            (fixture / "shell.qml").write_text(QML)
            home = fixture / "home"
            home.mkdir()
            runtime = fixture / "runtime"
            runtime.mkdir(mode=0o700)
            env = {**os.environ, "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"),
                "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
                "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(runtime),
                "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                "NIRI_SOCKET": str(fixture / "no-compositor.sock"), "NONCHALANT_COMPOSITOR": "niri",
                "DBUS_SYSTEM_BUS_ADDRESS": "unix:path=" + str(fixture / "no-system-bus")}
            for name in ("DBUS_SESSION_BUS_ADDRESS", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "HYPRLAND_INSTANCE_SIGNATURE", "DISPLAY"):
                env.pop(name, None)
            if os.environ.get("DECK_TEST_PYTHON"):
                env["DECK_TRAY_FIXTURE"] = str(ROOT / "tests/runtime/tray_fixture.py")
            config = home / ".config/nonchalant/config"
            config.mkdir(parents=True)
            (config / "bar.json").write_text('{"style":"deck"}')
            bus = fixture / "dbus.conf"
            bus.write_text('<busconfig><type>session</type><auth>EXTERNAL</auth>'
                f'<listen>unix:path={runtime / "bus"}</listen>'
                '<policy context="default"><allow send_destination="*"/>'
                '<allow receive_sender="*"/><allow own="*"/></policy></busconfig>')
            result = subprocess.run(["dbus-run-session", f"--config-file={bus}", "--", "qs", "-p", str(fixture), "--no-duplicate", "--no-color"],
                env=env, capture_output=True, text=True, timeout=75)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            # QtTest failures inside a test function print nothing here, so each function must prove it ran.
            markers = ["DECK_" + marker + "_PASSED" for marker in (
                "FOOTPRINT", "ACTIONS", "ROUTES", "CONTROLS", "HIDDEN", "REFINEMENT", "LAUNCHER",
                "LOCAL_ICONS", "STATIC_WEATHER", "PILLS", "NETWORK", "POWER", "BATTERY", "NARROW", "FOCUS", "FREQUENT", "AGENT_USAGE")]
            markers.append("DECK_TRAY_PASSED" if env.get("DECK_TEST_PYTHON") else "DECK_TRAY_SKIPPED")
            missing = [marker for marker in markers if marker not in output]
            self.assertEqual(missing, [], output)
            for failure in ("DECK_TIMEOUT", "DECK_ASSERTION", "Binding loop", "TypeError", "ReferenceError", "Unable to assign [undefined]", "FAIL!"):
                self.assertNotIn(failure, output, output)

if __name__ == "__main__":
    unittest.main()
