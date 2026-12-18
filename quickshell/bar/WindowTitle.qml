import Quickshell
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// The focused workspace's tape: one pill per tiled window, in tape order
// (column by column, top to bottom within a column). The focused window's
// pill shows its icon + app name ("Firefox", not the tab title); the
// others are circles with a dimmed icon. Click a pill to focus that window.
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
        // Every shell window is org.quickshell (Qt has one app id per
        // process); the Settings app gets its own name and icon.
        if (id === "org.quickshell" && w.title === "Settings")
            return { wid: w.id, name: "Settings", icon: Qt.resolvedUrl("../assets/settings-app.svg").toString(), leaving: false };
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
        const before = model === incomingModel && !bulk ? incoming.positions() : null;
        let moved = false;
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
                if (i !== p) { model.move(i, p, 1); moved = true; }
                if (model.get(p).name !== e.name) model.setProperty(p, "name", e.name);
                if (model.get(p).icon !== e.icon) model.setProperty(p, "icon", e.icon);
            }
            p++;
        }
        reaper.restart();
        if (moved && before) incoming.slideFrom(before);
    }

    // The focused workspace, for when no window has focus (an empty one).
    readonly property var focusedWsId: Niri.workspaces.find(x => x.is_focused)?.id ?? null
    onFocusedWsIdChanged: refresh()

    function refresh() {
        const w = win;
        let wsId, entries;
        let focus = w ? w.id : null;   // the wide pill
        if (w) {
            wsId = w.workspace_id;
            let list = tape(wsId);
            if (!list.some(x => x.id === w.id)) list = [w];      // floating
            entries = list.map(appInfo);
        } else {
            // No focused window. Either a shell panel took the keyboard
            // (launcher, control center, popouts, renaming): the workspace
            // still has windows, so leave the row exactly as it is, focused
            // pill included; it picks up from there when focus comes back.
            // Or it's an empty workspace / the last window here closed. niri
            // may report the focus loss before the workspace switch, so give
            // it a moment before treating it as "this workspace emptied"
            // (the pills shrink away).
            wsId = focusedWsId;
            if (wsId === null) return;
            if (wsId === curWs) {
                if (Niri.windowCount(wsId) === 0) emptied.restart();
                return;
            }
            // Another workspace with nothing focused: the overview (moving
            // between workspaces there focuses no window), or an empty
            // workspace. Show its windows, its last active one as the wide pill.
            entries = tape(wsId).map(appInfo);
            focus = Niri.workspaces.find(x => x.id === wsId)?.active_window_id ?? null;
        }

        if (curWs !== null && wsId !== curWs) {
            // Another workspace: old row out, new one in (an empty
            // workspace's row is just empty, so the old one slides away).
            const ow = Niri.workspaces.find(x => x.id === curWs);
            const nw = Niri.workspaces.find(x => x.id === wsId);
            const dy = ow && nw && ow.output === nw.output && ow.idx !== nw.idx ? (nw.idx > ow.idx ? 1 : -1) : 0;
            swap.stop();
            // The focused window came along (Mod+Alt+Up/Down moves it to
            // the next workspace): its pill stays put on screen while the
            // old workspace's pills slide away and the new one's slide in
            // around it, then it glides sideways into its slot.
            const carried = w && incoming.focusId === w.id ? w.id : null;
            const carriedX = carried !== null ? incoming.xOf(carried) : null;
            root.bulk = true;
            bulkEnd.restart();
            outgoing.animate = false;
            outgoing.ghostId = carried;      // leaves a gap where it was
            incoming.pinId = carried;        // doesn't ride the vertical slide
            outgoing.focusId = incoming.focusId;
            outgoingModel.clear();
            for (let i = 0; i < incomingModel.count; i++) {
                const m = incomingModel.get(i);
                if (!m.leaving) outgoingModel.append({ wid: m.wid, name: m.name, icon: m.icon, leaving: false });
            }
            incoming.focusId = focus;   // before the cells exist, so none animates
            incomingModel.clear();
            for (const e of entries) incomingModel.append(e);
            if (carriedX !== null) {
                incoming.forceLayout();
                const nowX = incoming.xOf(carried);
                const c = incoming.cellOf(carried);
                if (c && nowX !== null && Math.abs(carriedX - nowX) > 1) c.slideFrom(carriedX - nowX);
            }
            swap.outY = -dy * Theme.pillHeight;
            swap.inY = dy * Theme.pillHeight;
            swap.slide = dy !== 0;
            swap.start();
        } else {
            sync(incomingModel, entries);
            incoming.focusId = focus;
        }
        curWs = wsId;
    }
    Timer {
        id: emptied
        interval: 60
        onTriggered: if (!root.win && Niri.windowCount(root.focusedWsId) === 0) root.sync(incomingModel, [])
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

    visible: win !== null || searching || incomingModel.count > 0 || swap.running
    // Every cell carries a gap after it; the last one hangs past our edge.
    implicitWidth: searching ? searchPill.width : Math.max(0, incoming.implicitWidth - Theme.gap)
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
        property bool ghost: false
        property real pinY: 0
        readonly property real slideX: shift.x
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

        // Reordered (window moved along the tape): slide from the old slot.
        transform: Translate { id: shift; y: cell.pinY }
        z: main ? 1 : 0          // the window you moved passes over its neighbour
        function slideFrom(dx) {
            shift.x = dx;
            slide.restart();
        }
        NumberAnimation { id: slide; target: shift; property: "x"; to: 0; duration: root.slideDur; easing.type: Easing.OutCubic }

        Rectangle {
            id: pill
            height: parent.height
            width: cell.main ? cell.iconX + root.iconSize + 7 + cell.labelW + 11 : Theme.pillHeight
            Behavior on width { enabled: cell.animate && !root.bulk; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }
            radius: height / 2
            clip: true
            opacity: cell.ghost ? 0 : cell.shown
            scale: 0.6 + 0.4 * cell.shown
            color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
            border.width: 1
            border.color: Qt.alpha(Colors.outlineVariant, 0.5)

            // Hover / press state layer.
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.surfaceText
                opacity: click.pressed ? 0.16 : click.containsMouse ? 0.10 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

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
                // Inter's line box sits the capitals high; this centers them
                // (measured on screen: 1.5 device px at 1.75x).
                anchors.verticalCenterOffset: 0.86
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
                id: click
                anchors.fill: parent
                enabled: !cell.leaving && !cell.ghost
                hoverEnabled: true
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
        property var ghostId: null       // this window's cell keeps its space but isn't drawn
        property var pinId: null         // this window's cell ignores the strip's y slide
        anchors.right: parent.right
        anchors.rightMargin: -Theme.gap
        height: Theme.pillHeight

        Repeater {
            id: rep
            delegate: Cell {
                focusId: strip.focusId
                animate: strip.animate
                ghost: wid === strip.ghostId
                pinY: wid === strip.pinId ? -strip.y : 0
            }
        }

        function cellOf(wid) {
            for (let i = 0; i < rep.count; i++) {
                const c = rep.itemAt(i);
                if (c && c.wid === wid && !c.leaving) return c;
            }
            return null;
        }
        // Where a window's cell is drawn, measured from the strip's right
        // end: both strips are pinned to the same right edge, so this
        // compares across them (and doesn't wait for the strip itself to be
        // re-anchored after a layout).
        function xOf(wid) {
            const c = cellOf(wid);
            return c ? c.x + c.slideX - implicitWidth : null;
        }

        // Where each window's cell sits now (wid → x).
        function positions() {
            const out = {};
            for (let i = 0; i < rep.count; i++) {
                const c = rep.itemAt(i);
                if (c && !c.leaving) out[c.wid] = c.x;
            }
            return out;
        }
        // After a reorder: cells that moved jump to their new slot, then
        // glide there from where they were.
        function slideFrom(before) {
            forceLayout();
            for (let i = 0; i < rep.count; i++) {
                const c = rep.itemAt(i);
                if (c && !c.leaving && before[c.wid] !== undefined && Math.abs(before[c.wid] - c.x) > 1)
                    c.slideFrom(before[c.wid] - c.x);
            }
        }
    }

    Item {
        anchors.fill: parent
        opacity: root.searching ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }

        Strip { id: outgoing; model: outgoingModel; opacity: 0 }
        Strip { id: incoming; model: incomingModel }
    }

    Rectangle {
        id: searchPill
        anchors.right: parent.right
        height: Theme.pillHeight
        width: (Theme.pillHeight - root.iconSize) / 2 + root.iconSize + 7 + searchLabel.implicitWidth + 11
        radius: height / 2
        color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
        border.width: 1
        border.color: Qt.alpha(Colors.outlineVariant, 0.5)
        opacity: root.searching ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }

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
            anchors.verticalCenterOffset: 0.86   // as the window names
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
