pragma Singleton
import Quickshell
import Quickshell.Services.Notifications
import QtQuick

// The desktop notification server (replaces mako). Every notification is
// kept (tracked) as history until it's dismissed or its app withdraws it;
// new ones also show as a pop-up (notifications/Popups.qml) unless Do Not
// Disturb is on. The bell in the bar opens the history (bar/Bell.qml).
Singleton {
    id: root

    readonly property var history: server.trackedNotifications.values.slice().reverse()   // newest first
    readonly property int count: history.length

    // Unread = arrived since the history was last opened.
    property int unread: 0
    // Opening the history: everything's read, and the pop-ups go (they're
    // all in the list, and would sit on top of it).
    function markRead() {
        unread = 0;
        for (let i = popups.count - 1; i >= 0; i--) hidePopup(popups.get(i).nid);
    }

    // Pop-ups on screen, newest first: { nid, gen } rows (the Notification
    // objects are looked up by id; a ListModel can't hold them).
    readonly property ListModel popups: ListModel {}
    property var byId: ({})
    // When each notification arrived (for "2m ago").
    property var times: ({})

    readonly property int defaultTimeout: 5000

    function get(nid) { return byId[nid] ?? null; }

    // How long a pop-up stays, in ms; 0 = until dismissed.
    function timeoutFor(n) {
        if (n.urgency === NotificationUrgency.Critical) return 0;
        const t = n.expireTimeout;          // seconds; <= 0 = "server's choice"
        return t > 0 ? Math.max(2000, Math.min(t * 1000, 15000)) : defaultTimeout;
    }

    function indexOfPopup(nid) {
        for (let i = 0; i < popups.count; i++) if (popups.get(i).nid === nid) return i;
        return -1;
    }

    function hidePopup(nid) {
        const i = indexOfPopup(nid);
        if (i >= 0) popups.remove(i);
        // Transient notifications aren't meant to be kept.
        const n = byId[nid];
        if (n && n.transient) n.expire();
    }

    // Clicking a notification: its default action if it has one.
    function activate(n) {
        const a = n.actions.find(x => x.identifier === "default");
        if (a) a.invoke();
        else if (n.desktopEntry) {
            const e = DesktopEntries.byId(n.desktopEntry);
            if (e) e.execute();
        }
        dismiss(n);
    }

    function dismiss(n) {
        hidePopup(n.id);
        n.dismiss();
    }

    function clearAll() {
        popups.clear();
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
        unread = 0;
    }

    function receive(n) {
        n.tracked = true;
        const m = Object.assign({}, byId); m[n.id] = n; byId = m;
        const t = Object.assign({}, times); t[n.id] = Date.now(); times = t;
        n.closed.connect(() => {
            const i = root.indexOfPopup(n.id);
            if (i >= 0) root.popups.remove(i);
        });
        if (!Ui.ccOpen && Ui.popout !== "notifs") unread++;

        if (Dnd.enabled && n.urgency !== NotificationUrgency.Critical) return;
        if (Ui.popout === "notifs") return;        // already looking at the list
        const i = indexOfPopup(n.id);
        if (i >= 0) popups.setProperty(i, "gen", popups.get(i).gen + 1);   // replaced: restart its timer
        else popups.insert(0, { nid: n.id, gen: 0 });
        while (popups.count > 4) hidePopup(popups.get(popups.count - 1).nid);
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        imageSupported: true
        inlineReplySupported: false
        onNotification: n => root.receive(n)
    }

    // Notifications that survived a config reload (keepOnReload) still
    // need an entry in byId.
    Component.onCompleted: {
        const m = {}, t = {};
        for (const n of server.trackedNotifications.values) { m[n.id] = n; t[n.id] = Date.now(); }
        byId = m; times = t;
    }

    function ago(nid) {
        const s = Math.max(0, (clock.now - (times[nid] ?? clock.now)) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }
    // Ticks for the "2m ago" labels.
    QtObject {
        id: clock
        property real now: Date.now()
    }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: clock.now = Date.now() }
}
