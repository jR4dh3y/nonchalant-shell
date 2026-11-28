pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.components
import qs.modules.theme

Loader {
    id: root

    required property Item anchorItem
    property Item edgeItem: anchorItem
    readonly property bool available: (anchorItem?.visible ?? false) && (anchorItem?.enabled ?? false)
    readonly property bool popupOpen: item?.isOpen ?? false

    active: false
    onAvailableChanged: if (!available) item?.close()

    function toggle(): void {
        if (!available)
            return;
        active = true;
        item?.toggle();
    }

    sourceComponent: BarPopup {
        id: popup
        objectName: "agentUsagePopup"
        anchorItem: root.anchorItem
        edgeItem: root.edgeItem
        popupPadding: Math.round(Styling.fontSize(0))
        contentWidth: Math.min(details.implicitWidth + popupPadding * 2, Math.max(0,
            (root.anchorItem?.QsWindow.window?.width ?? 480) - shadowMargin * 2 - (leftBar ? (edgeItem?.width ?? 0) : 0)))
        contentHeight: Math.min((root.anchorItem?.QsWindow.window?.height ?? 720) * 0.65,
            details.implicitHeight + popupPadding * 2)

        AgentUsagePanel {
            id: details
            anchors.fill: parent
            opened: popup.isOpen
            screenName: root.anchorItem?.QsWindow.window?.screen?.name ?? ""
            Keys.onEscapePressed: popup.close()
            onCloseRequested: popup.close()
        }
    }
}
