pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.config
import qs.modules.theme

Singleton {
    id: root

    component Notif: QtObject {
        id: entry
        required property int id
        property Notification notification
        property list<var> actions: notification?.actions.map(action => ({
                    "identifier": action.identifier,
                    "text": action.text
                })) ?? []
        property bool popup: false
        // Capturar valores inmediatamente para evitar binding issues
        property string appIcon: ""
        property string appName: ""
        property string body: ""
        property string image: ""
        property string summary: ""
        property double time
        property string urgency: "normal"
        property int historyPriority: 0
        property string replaceKey: ""
        property var localActionHandlers: ({})
        property NotifTimer timer

        // Propiedades para cache de imágenes
        property string cachedAppIcon: ""
        property string cachedImage: ""

        // Indica si esta notificación fue cargada desde cache
        property bool isCached: false

        // A D-Bus replacement mutates the tracked object in place. Keep
        // a snapshot for history, even after the sender goes away.
        function capture() {
            if (!notification)
                return;
            appName = notification.appName || "Notification";
            body = notification.body;
            summary = notification.summary;
            urgency = String(notification.urgency);

            const icon = notification.appIcon;
            if (appIcon !== icon) {
                appIcon = icon;
                cachedAppIcon = "";
                root.cacheImageAsBase64(icon, data => {
                    if (appIcon === icon)
                        cachedAppIcon = data;
                });
            }
            const source = notification.image;
            if (image !== source) {
                image = source;
                cachedImage = "";
                root.cacheImageAsBase64(source, data => {
                    if (image === source)
                        cachedImage = data;
                });
            }
        }

        onNotificationChanged: capture()

        function refresh() {
            if (!notification || !root.list.includes(entry))
                return;
            capture();
            time = Date.now();
            const duration = notification.expireTimeout > 0 ? notification.expireTimeout : 4000;
            if (!root.popupInhibited && (!timer || timer.exitTimer.running)) {
                root.stopNotifTimer(entry);
                popup = true;
                timer = notifTimerComponent.createObject(root, { "id": entry.id, "interval": duration });
            } else if (timer && !timer.exitTimer.running) {
                timer.interval = duration;
                if (!timer.isPaused && !SuspendManager.isSuspending)
                    timer.restart();
            }
            if (root.list[root.list.length - 1] === entry)
                root.rebuildGroups();
            else
                root.list = [...root.list.filter(item => item !== entry), entry];
            root.saveNotifications();
        }

        property Connections updates: Connections {
            target: entry.notification
            function onSummaryChanged() { Qt.callLater(entry.refresh); }
            function onBodyChanged() { Qt.callLater(entry.refresh); }
            function onAppNameChanged() { Qt.callLater(entry.refresh); }
            function onAppIconChanged() { Qt.callLater(entry.refresh); }
            function onImageChanged() { Qt.callLater(entry.refresh); }
            function onUrgencyChanged() { Qt.callLater(entry.refresh); }
            function onExpireTimeoutChanged() { Qt.callLater(entry.refresh); }
            function onClosed(reason) {
                if (reason === NotificationCloseReason.CloseRequested)
                    root.discardNotification(entry.id);
            }
        }

        Component.onDestruction: {
            if (timer) {
                timer.stop();
                timer.destroy();
                timer = null;
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "id": notif.id,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
            "historyPriority": notif.historyPriority,
            "replaceKey": notif.replaceKey,
            "cachedAppIcon": notif.cachedAppIcon,
            "cachedImage": notif.cachedImage,
            "isCached": notif.isCached
        };
    }

    component NotifTimer: Timer {
        id: lifetime
        required property int id
        property bool isPaused: false
        property real startTime: Date.now()

        property Connections suspendConnections: Connections {
            target: SuspendManager
            function onWakingUp() {
                if (!isPaused) {
                    // Small delay after wake to prevent popups appearing while screen is still transitioning
                    wakeStartTimer.restart();
                }
            }
        }

        property Timer wakeStartTimer: Timer {
            id: wakeStartTimer
            interval: 1000
            repeat: false
            onTriggered: if (!isPaused)
                lifetime.start()
        }

        running: !isPaused && !SuspendManager.isSuspending && interval > 0
        property Timer exitTimer: Timer {
            interval: Motion.collapseDuration
            onTriggered: root.clearPopupById(lifetime.id)
        }

        onTriggered: {
            exitTimer.start();
            root.timeoutWithAnimation(id);
        }

        function pause() {
            isPaused = true;
            stop();
        }

        function resume() {
            isPaused = false;
            if (!exitTimer.running && !SuspendManager.isSuspending && interval > 0) {
                start();
            }
        }
    }

    property bool silent: false
    property alias dnd: root.silent
    property alias dndEnabled: root.silent

    function toggleSilent() {
        root.setSilent(!root.silent);
    }

    function toggleDnd() {
        root.toggleSilent();
    }

    function setSilent(value: bool) {
        if (root.silent === value) return;
        root.silent = value;
    }

    onSilentChanged: {
        if (root.silent) {
            root.dismissAllPopups();
        }
    }

    property list<Notif> list: []
    // Explicit list reassigned in rebuildGroups so toast ListViews rebind.
    property var popupList: []
    property string popupScreenName: ""

    // Keep a live stack on its original output even under focus-follows-mouse.
    function selectPopupScreen(outputs: list<string>, focused: string): string {
        if (outputs.includes(root.popupScreenName))
            return root.popupScreenName;
        return outputs.includes(focused) ? focused : (outputs[0] ?? "");
    }

    function updatePopupScreen() {
        root.popupScreenName = root.selectPopupScreen(Quickshell.screens.map(screen => screen.name), Visibilities.popupScreenName);
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.popupList.length)
                root.updatePopupScreen();
        }
    }
    property bool popupInhibited: silent

    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    FileView {
        id: notifFileView
        // QUICKSHELL-GIT: path: Quickshell.cachePath("notifications.json")
        path: Quickshell.env("HOME") + "/.cache/nonchalant/notifications.json"
        onLoaded: loadNotifications()
    }

    function stringifyList(list) {
        return JSON.stringify(list.map(notif => notifToJSON(notif)), null, 2);
    }

    function jsonToNotif(json) {
        return notifComponent.createObject(root, {
            "id": json.id,
            "actions": json.actions,
            "appIcon": json.cachedAppIcon || json.appIcon  // Usar cached si disponible
            ,
            "appName": json.appName,
            "body": json.body,
            "image": json.cachedImage || json.image  // Usar cached si disponible
            ,
            "summary": json.summary,
            "time": json.time,
            "urgency": json.urgency,
            "historyPriority": json.historyPriority || 0,
            "replaceKey": json.replaceKey || "",
            "cachedAppIcon": json.cachedAppIcon || "",
            "cachedImage": json.cachedImage || "",
            "isCached": json.isCached || true  // Default to true for loaded notifications
            ,
            "popup": false  // No popup para notificaciones cargadas
        });
    }

    function saveNotifications() {
        // Limitar notificaciones almacenadas a 5 por summary para evitar almacenamiento excesivo
        const limitedList = limitNotificationsPerSummary(root.list);
        notifFileView.setText(stringifyList(limitedList));
    }

    function limitNotificationsPerSummary(notifications) {
        var groups = {};

        notifications.forEach(notif => {
            const key = JSON.stringify([notif.appName, notif.summary]);
            if (!groups[key]) {
                groups[key] = [];
            }
            groups[key].push(notif);
        });

        const limitedNotifications = [];
        for (const key in groups) {
            const group = groups[key];
            group.sort((a, b) => b.time - a.time);
            limitedNotifications.push(...group.slice(0, 5));
        }

        return limitedNotifications;
    }

    function loadNotifications() {
        try {
            const data = JSON.parse(notifFileView.text());
            root.list = data.sort((a, b) => a.time - b.time).map(jsonToNotif);
            // Set idOffset to max id + 1
            let maxId = 0;
            root.list.forEach(notif => {
                if (notif.id > maxId)
                    maxId = notif.id;
                if (notif.id <= -1000000)
                    root.internalIdCounter = Math.max(root.internalIdCounter, Math.abs(notif.id) - 999999);
            });
            root.idOffset = maxId + 1;
        } catch (e) {
            console.log("No saved notifications or error loading:", e);
            root.list = [];
            root.idOffset = 0;
        }
        rebuildGroups();
    }

    onListChanged: rebuildGroups()

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            if (groups[b].historyPriority !== groups[a].historyPriority) {
                return groups[b].historyPriority - groups[a].historyPriority;
            }
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = Object.create(null);
        list.forEach((notif, index) => {
            // Verificar que la notificación es válida antes de agruparla
            if (!notif || !notif.appName || (!notif.summary && !notif.body)) {
                return;
            }

            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0,
                    historyPriority: 0,
                    totalCount: 0  // Conteo independiente del almacenamiento
                };
            }
            groups[notif.appName].notifications.push(notif);
            groups[notif.appName].totalCount++;
            // Always set to the latest time in the group
            groups[notif.appName].time = Math.max(groups[notif.appName].time, notif.time);
            groups[notif.appName].historyPriority = Math.max(groups[notif.appName].historyPriority || 0, notif.historyPriority || 0);
        });

        return groups;
    }

    // Explicit props so ListViews rebind reliably when the history list mutates.
    property var groupsByAppName: ({})
    property var popupGroupsByAppName: ({})
    property var appNameList: []
    property var popupAppNameList: []

    function rebuildGroups() {
        // Fresh array each time so QML property notifiers fire for toast windows.
        const popups = root.list.filter(notif => notif && notif.popup);
        if (popups.length && !root.popupList.length)
            root.updatePopupScreen();
        popupList = popups;
        if (!popups.length)
            root.popupScreenName = "";
        groupsByAppName = groupsForList(root.list);
        popupGroupsByAppName = groupsForList(popupList);
        appNameList = appNameListForGroups(groupsByAppName);
        popupAppNameList = appNameListForGroups(popupGroupsByAppName);
    }

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    property int internalIdCounter: 1
    signal initDone
    signal notify(notification: var)
    signal discard(id: var)
    signal discardAll
    signal timeout(id: var)

    NotificationServer {
        id: notifServer
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: notification => {
            // Verificar que la notificación tiene contenido válido antes de procesarla
            if (!notification || (!notification.summary && !notification.body)) {
                return;
            }

            notification.tracked = true;
            const newNotifObject = notifComponent.createObject(root, {
                "id": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now()
            });

            // Usar Qt.callLater para evitar race conditions al actualizar la lista
            Qt.callLater(() => {
                root.list = [...root.list, newNotifObject];
                saveNotifications();
            });

            // Queue transient notification data for interested views.
            if (!root.popupInhibited) {
                newNotifObject.popup = true;
                // expireTimeout <= 0 means "default", not "instant" (0ms fires immediately).
                const expireMs = (notification.expireTimeout && notification.expireTimeout > 0)
                    ? notification.expireTimeout
                    : 4000;
                newNotifObject.timer = notifTimerComponent.createObject(root, {
                    "id": newNotifObject.id,
                    "interval": expireMs
                });
            }

            root.notify(newNotifObject);
        }
    }

    function notifyInternal(options) {
        if (!options || (!options.summary && !options.body)) {
            return null;
        }

        if (options.replaceKey) {
            const existingIds = root.list.filter(notif => notif && notif.replaceKey === options.replaceKey).map(notif => notif.id);
            if (existingIds.length > 0) {
                root.discardNotifications(existingIds);
            }
        }

        const notificationId = -1000000 - root.internalIdCounter++;
        const newNotifObject = notifComponent.createObject(root, {
            "id": notificationId,
            "actions": options.actions || [],
            "appIcon": options.appIcon || "",
            "appName": options.appName || "Nonchalant",
            "body": options.body || "",
            "image": options.image || "",
            "summary": options.summary || "",
            "time": options.time || Date.now(),
            "urgency": options.urgency || NotificationUrgency.Normal,
            "historyPriority": options.historyPriority || 0,
            "replaceKey": options.replaceKey || "",
            "localActionHandlers": options.actionHandlers || {},
            "popup": (!root.popupInhibited || options.bypassDoNotDisturb === true) && options.popup !== false,
            "isCached": false
        });

        if (newNotifObject.popup) {
            newNotifObject.timer = notifTimerComponent.createObject(root, {
                "id": newNotifObject.id,
                "interval": options.expireTimeout || 4000
            });
        }

        root.list = [...root.list, newNotifObject];
        saveNotifications();
        root.notify(newNotifObject);
        return newNotifObject;
    }

    function discardNotification(id) {
        const index = root.list.findIndex(notif => notif.id === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (index !== -1) {
            stopNotifTimer(root.list[index]);
            root.list = root.list.filter(notif => notif.id !== id);
            saveNotifications();
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss();
        }
        root.discard(id);
    }

    function discardNotifications(ids) {
        if (!ids || ids.length === 0)
            return;

        var idsMap = {};
        ids.forEach(id => {
            idsMap[id] = true;
        });

        const newList = root.list.filter(notif => {
            if (!idsMap[notif.id])
                return true;
            stopNotifTimer(notif);
            return false;
        });
        const removedCount = root.list.length - newList.length;

        if (removedCount > 0) {
            root.list = newList;
            saveNotifications();
        }

        ids.forEach(id => {
            const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
            if (notifServerIndex !== -1) {
                notifServer.trackedNotifications.values[notifServerIndex].dismiss();
            }
            root.discard(id);
        });
    }

    function discardAllNotifications() {
        root.list.forEach(stopNotifTimer);
        root.list = [];
        saveNotifications();
        notifServer.trackedNotifications.values.slice().forEach(notif => {
            notif.dismiss();
        });
        root.discardAll();
    }

    signal timeoutWithAnimation(id: var)

    function stopNotifTimer(notif) {
        if (!notif || !notif.timer)
            return;
        try {
            notif.timer.stop();
            notif.timer.destroy();
        } catch (e) {}
        notif.timer = null;
    }

    function clearPopupById(id) {
        const targetId = Number(id);
        let changed = false;
        for (let i = 0; i < root.list.length; i++) {
            const notif = root.list[i];
            if (!notif || Number(notif.id) !== targetId)
                continue;
            stopNotifTimer(notif);
            if (notif.popup) {
                notif.popup = false;
                changed = true;
            }
            root.timeout(notif.id);
            break;
        }
        if (changed)
            rebuildGroups();
    }

    // Drop every live toast for an app name (X on a grouped toast).
    function dismissPopupApp(appName) {
        const name = String(appName || "");
        if (!name)
            return;
        let changed = false;
        for (let i = 0; i < root.list.length; i++) {
            const notif = root.list[i];
            if (!notif || !notif.popup)
                continue;
            if (String(notif.appName) !== name)
                continue;
            stopNotifTimer(notif);
            notif.popup = false;
            root.timeout(notif.id);
            changed = true;
        }
        if (changed)
            rebuildGroups();
    }

    // Hide every live toast regardless of app.
    function dismissAllPopups() {
        let changed = false;
        for (let i = 0; i < root.list.length; i++) {
            const notif = root.list[i];
            if (!notif || !notif.popup)
                continue;
            stopNotifTimer(notif);
            notif.popup = false;
            root.timeout(notif.id);
            changed = true;
        }
        if (changed)
            rebuildGroups();
    }

    function timeoutAll() {
        dismissAllPopups();
    }

    function attemptInvokeAction(id, notifIdentifier, autoDiscard = true) {
        let invoked = false;
        const notifIndex = root.list.findIndex(notif => notif.id === id);
        if (notifIndex !== -1) {
            const localHandlers = root.list[notifIndex].localActionHandlers || {};
            const localHandler = localHandlers[notifIdentifier];
            if (typeof localHandler === "function") {
                localHandler(id);
                invoked = true;
            }
        }

        const notifServerIndex = notifServer.trackedNotifications.values.findIndex(notif => notif.id + root.idOffset === id);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find(action => action.identifier === notifIdentifier);
            if (action) {
                action.invoke();
                invoked = true;
            }
        }
        if (invoked && autoDiscard && root.list.some(notif => notif.id === id)) {
            root.discardNotification(id);
        }
        return invoked;
    }

    function pauseGroupTimers(appName) {
        root.popupList.forEach(notif => {
            if (notif.appName === appName && notif.timer) {
                notif.timer.pause();
            }
        });
    }

    function resumeGroupTimers(appName) {
        root.popupList.forEach(notif => {
            if (notif.appName === appName && notif.timer) {
                notif.timer.resume();
            }
        });
    }

    function pauseAllTimers() {
        root.popupList.forEach(notif => {
            if (notif.timer) {
                notif.timer.pause();
            }
        });
    }

    function resumeAllTimers() {
        root.popupList.forEach(notif => {
            if (notif.timer) {
                notif.timer.resume();
            }
        });
    }

    function hideAllPopups() {
        dismissAllPopups();
    }

    IpcHandler {
        target: "notifications"

        function dismissAll() {
            root.dismissAllPopups();
        }

        function dismissApp(appName: string) {
            root.dismissPopupApp(appName);
        }
    }

    property int activeXhrCount: 0
    property int maxConcurrentXhr: 3

    function cacheImageAsBase64(imageUrl, callback) {
        if (!imageUrl || imageUrl.startsWith("data:")) {
            callback(imageUrl);
            return;
        }

        if (!imageUrl.startsWith("http://") && !imageUrl.startsWith("https://")) {
            callback(imageUrl);
            return;
        }

        if (imageUrl.length > 2048) {
            callback(imageUrl);
            return;
        }

        if (activeXhrCount >= maxConcurrentXhr) {
            callback(imageUrl);
            return;
        }

        activeXhrCount++;
        var xhr = new XMLHttpRequest();
        xhr.open("GET", imageUrl, true);
        xhr.responseType = "arraybuffer";
        xhr.timeout = 5000;

        var cleanupXhr = function () {
            activeXhrCount--;
            xhr = null;
        };

        xhr.onload = function () {
            if (xhr.status === 200 && xhr.response) {
                try {
                    var arrayBuffer = xhr.response;
                    var bytes = new Uint8Array(arrayBuffer);
                    var binary = '';
                    var len = Math.min(bytes.byteLength, 1024 * 1024);
                    for (var i = 0; i < len; i++) {
                        binary += String.fromCharCode(bytes[i]);
                    }
                    var base64 = btoa(binary);

                    var mimeType = "image/png";
                    var lowerUrl = imageUrl.toLowerCase();
                    if (lowerUrl.includes(".jpg") || lowerUrl.includes(".jpeg")) {
                        mimeType = "image/jpeg";
                    } else if (lowerUrl.includes(".gif")) {
                        mimeType = "image/gif";
                    } else if (lowerUrl.includes(".webp")) {
                        mimeType = "image/webp";
                    }

                    callback("data:" + mimeType + ";base64," + base64);
                } catch (e) {
                    callback(imageUrl);
                }
            } else {
                callback(imageUrl);
            }
            cleanupXhr();
        };

        xhr.onerror = function () {
            callback(imageUrl);
            cleanupXhr();
        };

        xhr.ontimeout = function () {
            callback(imageUrl);
            cleanupXhr();
        };

        xhr.send();
    }

    Component.onCompleted: {
        // History groups must exist before FileView finishes; then load disk cache.
        rebuildGroups();
        notifFileView.reload();
        root.initDone();
    }
}
