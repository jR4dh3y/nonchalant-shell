pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme

ColumnLayout {
    id: root
    property string armedAction: ""
    signal actionRequested(string action)
    spacing: Styling.fontSize(0) * 0.5

    function actionLabel(action: string): string {
        return ({ lock: "Lock", suspend: "Sleep", hibernate: "Hibernate", logout: "Log out", reboot: "Restart", poweroff: "Shut down" })[action] ?? "";
    }
    function cancelConfirmation(): void {
        root.armedAction = "";
        confirmation.stop();
    }
    function choose(action: string): void {
        if (["logout", "reboot", "poweroff"].includes(action) && root.armedAction !== action) {
            root.armedAction = action;
            confirmation.restart();
            return;
        }
        confirmation.stop();
        root.armedAction = "";
        root.actionRequested(action);
    }
    Timer { id: confirmation; interval: 3000; onTriggered: root.armedAction = "" }
    Keys.onEscapePressed: event => {
        if (root.armedAction !== "") { root.armedAction = ""; confirmation.stop(); event.accepted = true; }
        else event.accepted = false;
    }
    DeckBattery {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(root.height * 0.28, Styling.fontSize(0) * 8)
    }
    DeckCard {
        objectName: "deckBatteryProfiles"
        Layout.fillWidth: true
        visible: PowerProfile.availableProfiles.length > 0
        padding: root.spacing
        order: 1
        RowLayout {
            Layout.fillWidth: true
            spacing: root.spacing
            Repeater {
                model: PowerProfile.availableProfiles
                DeckAction {
                    required property string modelData
                    objectName: "deckProfile-" + modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    centerContents: true
                    accent: true
                    description: PowerProfile.getProfileDisplayName(modelData)
                    label: root.width < Styling.fontSize(0) * 30 ? "" : description
                    glyph: PowerProfile.getProfileIcon(modelData)
                    selected: PowerProfile.currentProfile === modelData
                    onClicked: PowerProfile.setProfile(modelData)
                }
            }
        }
    }
    GridLayout {
        objectName: "deckPowerActions"
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 2
        flow: GridLayout.TopToBottom
        rows: 3
        uniformCellWidths: true
        uniformCellHeights: true
        columnSpacing: root.spacing
        rowSpacing: root.spacing
        Repeater {
            model: ["lock", "suspend", "hibernate", "logout", "reboot", "poweroff"]
            DeckAction {
                id: actionTile
                required property string modelData
                objectName: "deckPower-" + modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                Layout.minimumHeight: 0
                kind: DeckAction.Action
                framed: true
                rightPadding: selected ? root.spacing * 5 : padding
                labelAlignment: Text.AlignLeft
                padding: root.spacing * (root.width < Styling.fontSize(0) * 28 ? 1 : 2)
                accent: true
                destructive: modelData === "poweroff"
                glyph: ({ lock: Icons.lock, suspend: Icons.suspend, hibernate: Icons.hibernate, logout: Icons.logout, reboot: Icons.reboot, poweroff: Icons.shutdown })[modelData]
                label: root.actionLabel(modelData) + (selected ? "?" : "")
                selected: root.armedAction === modelData
                onClicked: root.choose(modelData)

                DeckAction {
                    objectName: actionTile.selected ? "deckPowerCancel" : ""
                    visible: actionTile.selected
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.margins: root.spacing / 2
                    kind: DeckAction.Icon
                    glyph: Icons.cancel
                    ink: actionTile.ink
                    description: "Cancel"
                    onClicked: root.cancelConfirmation()
                }
            }
        }
    }
}
