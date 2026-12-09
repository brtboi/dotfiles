import Quickshell
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// The focused workspace's tape: one pill per tiled window, in tape order
// (column by column, top to bottom within a column). The focused window's
// pill shows its icon + app name ("Firefox", not the tab title); the
// others are circles with a dimmed icon. Click a circle to focus it.
// A floating focused window shows alone.
//
// The row is a ListModel kept in step with niri (diffed by window id), so
// everything animates: moving focus shrinks the old pill to a circle and
// grows the new one; a window that opens grows in from nothing, one that
// closes shrinks away, one that moves slides over (the row reflows as the
// widths animate). Switching workspace slides the whole row up/down, or
// crossfades when the content didn't move (e.g. another monitor).
Item {
    id: root

    readonly property var win: Niri.focusedWindow
    readonly property int maxTextWidth: 280
    readonly property int slideDur: 300
    readonly property int iconSize: 16

    property var curWs: null
    // Set while the row is rebuilt wholesale (startup, workspace switch):
    // cells made then appear at full size instead of growing in. Cleared
    // by a timer since the Repeater creates them a moment later.
    property bool bulk: true
    Timer { id: bulkEnd; interval: 120; running: true; onTriggered: root.bulk = false }

    // Shorter names for apps whose official one is a mouthful.
    readonly property var shortNames: ({
        "Visual Studio Code": "VS Code",
    })

    function appInfo(w) {
        const id = w.app_id ?? "";
        const entry = id ? DesktopEntries.heuristicLookup(id) : null;
        let name = entry?.name ?? "";
        name = shortNames[name] ?? name;
        if (!name && id) {
            const last = id.split(".").pop();
            name = last.charAt(0).toUpperCase() + last.slice(1);
        }
        return {
            wid: w.id,
            name: name || (w.title ?? ""),
            icon: Quickshell.iconPath(entry?.icon || id, "application-x-executable"),
            leaving: false
        };
    }

    // Tiled windows of a workspace in tape order.
    function tape(wsId) {
        const list = [];
        for (const k in Niri.windows) {
            const w = Niri.windows[k];
            const p = w.layout?.pos_in_scrolling_layout;
            if (w.workspace_id === wsId && p) list.push({ w, c: p[0], r: p[1] });
        }
        list.sort((a, b) => a.c - b.c || a.r - b.r);
        return list.map(x => x.w);
    }

    function indexOf(model, wid) {
        for (let i = 0; i < model.count; i++)
            if (model.get(i).wid === wid && !model.get(i).leaving) return i;
        return -1;
    }

    // Make `model` read `entries` with as few changes as possible: gone
    // windows are marked leaving (they shrink away, then get removed), new
    // ones inserted (they grow in), moved ones moved, renamed ones updated.
    function sync(model, entries) {
        const want = new Set(entries.map(e => e.wid));
        for (let i = 0; i < model.count; i++) {
            const m = model.get(i);
            if (!m.leaving && !want.has(m.wid)) model.setProperty(i, "leaving", true);
        }
        let p = 0;
        for (const e of entries) {
            while (p < model.count && model.get(p).leaving) p++;
            const i = indexOf(model, e.wid);
            if (i < 0) {
                model.insert(p, e);
            } else {
                if (i !== p) model.move(i, p, 1);
                if (model.get(p).name !== e.name) model.setProperty(p, "name", e.name);
                if (model.get(p).icon !== e.icon) model.setProperty(p, "icon", e.icon);
            }
            p++;
        }
        reaper.restart();
    }

    function refresh() {
        const w = win;
        if (!w) return;
        let list = tape(w.workspace_id);
        if (!list.some(x => x.id === w.id)) list = [w];          // floating
        const entries = list.map(appInfo);

        if (curWs !== null && w.workspace_id !== curWs) {
            // Another workspace: old row out, new one in.
            const dy = Niri.focusShift.dy;
            swap.stop();
            root.bulk = true;
            bulkEnd.restart();
            outgoing.animate = false;
            outgoing.focusId = incoming.focusId;
            outgoingModel.clear();
            for (let i = 0; i < incomingModel.count; i++) {
                const m = incomingModel.get(i);
                if (!m.leaving) outgoingModel.append({ wid: m.wid, name: m.name, icon: m.icon, leaving: false });
            }
            incoming.focusId = w.id;          // before the cells exist, so none animates
            incomingModel.clear();
            for (const e of entries) incomingModel.append(e);
            swap.outY = -dy * Theme.pillHeight;
            swap.inY = dy * Theme.pillHeight;
            swap.slide = dy !== 0;
            swap.start();
        } else {
            sync(incomingModel, entries);
            incoming.focusId = w.id;
        }
        curWs = w.workspace_id;
        focusName = entries.find(e => e.wid === w.id)?.name ?? "";
    }

    onWinChanged: refresh()
    Connections {
        target: Niri
        function onWindowsChanged() { root.refresh(); }
    }
    Component.onCompleted: refresh()

    // Drops shrunk-away cells once their animation is over.
    Timer {
        id: reaper
        interval: root.slideDur + 50
        onTriggered: {
            for (let i = incomingModel.count - 1; i >= 0; i--)
                if (incomingModel.get(i).leaving) incomingModel.remove(i);
        }
    }

    ListModel { id: incomingModel }
    ListModel { id: outgoingModel }

    // While the launcher is open on this monitor, the pills crossfade into
    // a "Search" pill, as if the launcher were the focused window.
    property string screenName: ""
    readonly property bool searching: Launcher.open && Launcher.output === screenName

    // Search <-> windows is one motion: the Search pill grows out of (and
    // shrinks back into) the focused window's pill, the windows fade out
    // fast and "Search" fades in just after (and the reverse), all on one
    // duration and easing. `morphing` limits the width easing to that swap
    // so it doesn't add lag to ordinary focus moves.
    readonly property int morphDur: 260
    property bool morphing: false
    onSearchingChanged: { morphing = true; morphEnd.restart(); }
    Timer { id: morphEnd; interval: root.morphDur + 40; onTriggered: root.morphing = false }

    property string focusName: ""
    TextMetrics {
        id: focusMetrics
        text: root.focusName
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.weight: Font.Medium
    }
    readonly property real iconX: (Theme.pillHeight - iconSize) / 2
    readonly property real focusPillWidth: iconX + iconSize + 7 + Math.min(focusMetrics.advanceWidth, maxTextWidth) + 11

    visible: win !== null || searching
    // Every cell carries a gap after it; the last one hangs past our edge.
    implicitWidth: searching ? searchPill.width : Math.max(0, incoming.implicitWidth - Theme.gap)
    Behavior on implicitWidth {
        enabled: root.morphing
        NumberAnimation { duration: root.morphDur; easing.type: Easing.OutCubic }
    }
    implicitHeight: Theme.pillHeight

    // One window: a circle, or a pill with the name when focused. `shown`
    // scales its whole slot (pill + gap) from 0 to 1 to grow in / shrink out.
    component Cell: Item {
        id: cell
        required property int wid
        required property string name
        required property string icon
        required property bool leaving
        property var focusId: null
        property bool animate: false
        readonly property bool main: wid === focusId && !leaving
        readonly property real iconX: (Theme.pillHeight - root.iconSize) / 2
        readonly property real labelW: Math.min(label.implicitWidth, root.maxTextWidth)
        property real shown: animate && !root.bulk ? 0 : 1

        Component.onCompleted: shown = 1
        Binding on shown { when: cell.leaving; value: 0 }
        Behavior on shown { enabled: cell.animate && !root.bulk; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }

        width: (pill.width + Theme.gap) * shown
        height: Theme.pillHeight
        clip: true

        Rectangle {
            id: pill
            height: parent.height
            width: cell.main ? cell.iconX + root.iconSize + 7 + cell.labelW + 11 : Theme.pillHeight
            Behavior on width { enabled: cell.animate && !root.bulk; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }
            radius: height / 2
            clip: true
            opacity: cell.shown
            scale: 0.6 + 0.4 * cell.shown
            color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
            border.width: 1
            border.color: Qt.alpha(Colors.outlineVariant, 0.5)

            IconImage {
                x: cell.iconX
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: root.iconSize
                source: cell.icon
                asynchronous: true
                opacity: cell.main ? 1 : 0.6
                Behavior on opacity { enabled: cell.animate && !root.bulk; NumberAnimation { duration: root.slideDur } }
            }
            Text {
                id: label
                x: cell.iconX + root.iconSize + 7
                width: cell.labelW
                anchors.verticalCenter: parent.verticalCenter
                text: cell.name
                elide: Text.ElideRight
                color: Colors.surfaceText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
                opacity: cell.main ? 1 : 0
                Behavior on opacity { enabled: cell.animate && !root.bulk; NumberAnimation { duration: root.slideDur * 0.6; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !cell.main && !cell.leaving
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(cell.wid)])
            }
        }
    }

    component Strip: Row {
        id: strip
        property alias model: rep.model
        property var focusId: null
        property bool animate: true
        anchors.right: parent.right
        anchors.rightMargin: -Theme.gap
        height: Theme.pillHeight

        Repeater {
            id: rep
            delegate: Cell {
                focusId: strip.focusId
                animate: strip.animate
            }
        }
    }

    Item {
        anchors.fill: parent
        opacity: root.searching || root.win === null ? 0 : 1
        // Out fast; back in only once Search has mostly gone.
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: root.searching ? 0 : 90 }
                NumberAnimation { duration: root.searching ? 90 : root.morphDur - 90; easing.type: Easing.OutCubic }
            }
        }

        Strip { id: outgoing; model: outgoingModel; opacity: 0 }
        Strip { id: incoming; model: incomingModel }
    }

    Rectangle {
        id: searchPill
        anchors.right: parent.right
        height: Theme.pillHeight
        readonly property real fullWidth: root.iconX + root.iconSize + 7 + searchLabel.implicitWidth + 11
        // Starts from the focused window's pill and grows to its own size.
        width: root.searching || root.win === null ? fullWidth : root.focusPillWidth
        Behavior on width { NumberAnimation { duration: root.morphDur; easing.type: Easing.OutCubic } }
        clip: true
        radius: height / 2
        color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
        border.width: 1
        border.color: Qt.alpha(Colors.outlineVariant, 0.5)
        opacity: root.searching ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: root.searching ? 90 : 0 }
                NumberAnimation { duration: root.searching ? root.morphDur - 90 : 90; easing.type: Easing.OutCubic }
            }
        }

        MaterialIcon {
            x: (Theme.pillHeight - root.iconSize) / 2
            anchors.verticalCenter: parent.verticalCenter
            icon: "search"
            size: root.iconSize
            color: Colors.primary
        }
        Text {
            id: searchLabel
            x: (Theme.pillHeight - root.iconSize) / 2 + root.iconSize + 7
            anchors.verticalCenter: parent.verticalCenter
            text: "Search"
            color: Colors.surfaceText
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.weight: Font.Medium
        }
    }

    ParallelAnimation {
        id: swap
        property real outY: 0
        property real inY: 0
        property bool slide: false
        readonly property int dur: slide ? root.slideDur : 180

        NumberAnimation { target: outgoing; property: "y"; from: 0; to: swap.outY; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: outgoing; property: "opacity"; from: 1; to: 0; duration: swap.slide ? swap.dur : 120; easing.type: swap.slide ? Easing.InQuad : Easing.OutCubic }
        NumberAnimation { target: incoming; property: "y"; from: swap.inY; to: 0; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: incoming; property: "opacity"; from: swap.slide ? 1 : 0; to: 1; duration: swap.dur; easing.type: Easing.OutCubic }
    }
}
