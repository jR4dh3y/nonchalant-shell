import QtQuick
import qs.modules.services

// Animate the viewport once, regardless of history length. New arrivals
// during the transition must survive the clear.
NotificationAnimation {
    id: root
    property list<int> pending: []

    function clear(): void {
        if (running || !Notifications.list.length)
            return;
        pending = Notifications.list.map(notice => notice.id);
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
