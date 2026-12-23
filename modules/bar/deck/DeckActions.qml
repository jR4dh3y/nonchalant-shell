pragma Singleton
import QtQuick
import Quickshell
import qs.modules.services
import "../../services/LocalIcon.js" as LocalIcon

// Focus changes hand keyboard ownership back to the desktop in every Deck entry.
Singleton {
    function iconSource(name: string): string {
        if (!LocalIcon.allowed(name) || name === "image-missing")
            return "";
        if (name.startsWith("/"))
            return encodeURI("file://" + name);
        return name.includes(":") ? name : Quickshell.iconPath(name, true);
    }

    function focusWindow(id: string): void {
        Visibilities.closeActiveBarPopup();
        CompositorService.focusWindow(id);
    }
    function focusWorkspace(id: string): void {
        Visibilities.closeActiveBarPopup();
        CompositorService.focusWorkspace(id);
    }
    function adjacentWorkspace(output: string, direction: int): void {
        Visibilities.closeActiveBarPopup();
        CompositorService.focusAdjacentWorkspace(output, direction);
    }
}
