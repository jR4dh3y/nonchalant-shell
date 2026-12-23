import QtQuick
import qs.modules.services

// Animate the viewport once, regardless of history length. New arrivals
// during the transition must survive the clear.
NotificationAnimation {
    id: root
    property list<int> pending: []

    function clear(): void {
        clearIds(Notifications.list.map(notice => notice.id));
    }

    function clearIds(ids: list<int>): void {
        if (running || !ids.length)
            return;
        pending = ids;
        startDestroy();
    }

    onDestroyFinished: {
        Notifications.discardNotifications(pending);
        pending = [];
        targetItem.opacity = 1;
        targetItem.scale = 1;
    }
    Component.onDestruction: {
        if (pending.length)
            Notifications.discardNotifications(pending);
    }
}
