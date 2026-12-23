pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs.modules.components
import qs.modules.theme

ColumnLayout {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    property QsMenuHandle menu: null
    property SystemTrayItem menuItem: null
    readonly property list<SystemTrayItem> items: SystemTray.items.values
    property list<QsMenuHandle> history: []
    signal actionTriggered()
    function resetMenu(): void { menu = null; menuItem = null; history = []; }
    onItemsChanged: if (menuItem && !items.includes(menuItem)) resetMenu()
    spacing: Styling.fontSize(0) * 0.5
    DeckCard {
        objectName: "deckTrayStrip"
        Layout.fillWidth: true
        visible: root.menu === null
        padding: root.spacing / 2
        order: 2
        Flickable {
            id: strip
            Layout.fillWidth: true
            Layout.preferredHeight: Styling.fontSize(0) * 2
            contentWidth: icons.implicitWidth
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            WheelHandler {
                enabled: strip.contentWidth > strip.width
                onWheel: event => {
                    strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width,
                        strip.contentX - (event.angleDelta.y || event.angleDelta.x)));
                    event.accepted = true;
                }
            }
            Row {
                id: icons
                spacing: root.spacing / 2
                Repeater {
                    model: SystemTray.items
                    DeckAction {
                        required property SystemTrayItem modelData
                        objectName: "deckTrayItem-" + (modelData?.id ?? "")
                        kind: DeckAction.Icon
                        imageSource: DeckActions.iconSource(modelData?.icon ?? "")
                        glyph: Icons.apps
                        description: modelData?.title || modelData?.id || "Background app"
                        onClicked: {
                            if (!modelData) return;
                            if (modelData.onlyMenu && modelData.hasMenu) {
                                root.showMenu(modelData);
                            } else {
                                modelData.activate();
                                root.actionTriggered();
                            }
                        }
                        onSecondaryClicked: if (modelData?.hasMenu) root.showMenu(modelData)
                    }
                }
            }
        }
    }
    function showMenu(item: SystemTrayItem): void {
        menuItem = item;
        menu = item.menu;
    }
    DeckCard {
        objectName: "deckTrayHeader"
        visible: root.menu !== null
        Layout.fillWidth: true
        order: 0
        padding: Styling.fontSize(0) * 0.4
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Styling.fontSize(0) * 2
            DeckAction {
                objectName: "deckTrayBack"
                glyph: Icons.caretLeft
                label: "Back"
                onClicked: {
                    if (root.history.length > 0) {
                        root.menu = root.history[root.history.length - 1];
                        root.history = root.history.slice(0, -1);
                    } else root.resetMenu();
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: root.menuItem ? (root.menuItem.title || root.menuItem.id) : ""
                elide: Text.ElideRight
                font.weight: Font.DemiBold
            }
        }
    }
    DeckCard {
        objectName: "deckTrayBody"
        visible: root.menu !== null
        Layout.fillWidth: true
        Layout.fillHeight: true
        order: 1
        ScrollView {
            id: list
            objectName: "deckTrayList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            contentWidth: availableWidth
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ColumnLayout {
                width: list.availableWidth
                spacing: Styling.fontSize(0) * 0.5
                QsMenuOpener { id: opener; menu: root.menu }
                Repeater {
                    model: root.menu ? (opener.children?.values ?? []) : []
                    DeckAction {
                        required property QsMenuEntry modelData
                        objectName: "deckTrayMenu-" + (modelData?.text ?? "")
                        Layout.fillWidth: true
                        visible: modelData !== null && !modelData.isSeparator
                        enabled: modelData?.enabled ?? false
                        imageSource: DeckActions.iconSource(modelData?.icon ?? "")
                        glyph: modelData?.hasChildren ? Icons.caretRight : (modelData?.checkState === Qt.Checked ? Icons.check : "")
                        label: modelData?.text ?? ""
                        maximumLabelWidth: root.width
                        onClicked: {
                            if (!modelData) return;
                            if (modelData.hasChildren) {
                                root.history = root.history.concat([root.menu]);
                                root.menu = modelData;
                            } else { modelData.triggered(); root.actionTriggered(); }
                        }
                    }
                }
            }
        }
    }
    onVisibleChanged: if (!visible) resetMenu()
}
