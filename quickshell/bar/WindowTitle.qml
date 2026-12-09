import Quickshell
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// The focused window in its tape: the app's icon + name ("Firefox", not the
// tab title), with the windows just before and after it in the tape as dim
// icons. Tape order is column by column, top to bottom within a column.
// Floating windows show alone.
//
// Moving focus within a workspace slides the carousel: the name shrinks
// off the old window and grows on the new one while the neighbours shift
// in/out (widths and opacities animate, so the strip moves by itself).
// Switching workspace slides the whole strip up/down (or crossfades when
// the content didn't move, e.g. another monitor).
Pill {
    id: root

    readonly property var win: Niri.focusedWindow
    readonly property int maxTextWidth: 360
    readonly property int slideDur: 300
    readonly property int iconSize: 16

    property var curWs: null
    property string curKey: ""
    property bool switching: false     // whole-strip swap (workspace change)

    function appInfo(w) {
        if (!w) return { name: "", icon: "" };
        const id = w.app_id ?? "";
        const entry = id ? DesktopEntries.heuristicLookup(id) : null;
        let name = entry?.name ?? "";
        if (!name && id) {
            const last = id.split(".").pop();
            name = last.charAt(0).toUpperCase() + last.slice(1);
        }
        return {
            name: name || (w.title ?? ""),
            icon: Quickshell.iconPath(entry?.icon || id, "application-x-executable")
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

    function refresh() {
        const w = win;
        if (!w) { curWs = null; curKey = ""; return; }
        let list = tape(w.workspace_id);
        if (!list.some(x => x.id === w.id)) list = [w];          // floating
        const entries = list.map(x => Object.assign({ id: x.id }, appInfo(x)));
        const key = entries.map(e => `${e.id}:${e.name}:${e.icon}`).join("|");
        const idx = entries.findIndex(e => e.id === w.id);

        if (curWs !== null && w.workspace_id !== curWs) {
            // Another workspace: old strip out, new one in.
            const dy = Niri.focusShift.dy;
            swap.stop();
            outgoing.animate = false;
            outgoing.entries = incoming.entries;
            outgoing.focusIdx = incoming.focusIdx;
            incoming.animate = false;
            switching = true;
            incoming.entries = entries;
            incoming.focusIdx = idx;
            swap.outY = -dy * viewport.height;
            swap.inY = dy * viewport.height;
            swap.slide = dy !== 0;
            swap.start();
            Qt.callLater(() => incoming.animate = true);
        } else {
            if (key !== curKey) {
                // Windows opened/closed/moved: rebuild without animating.
                incoming.animate = false;
                incoming.entries = entries;
                incoming.focusIdx = idx;
                Qt.callLater(() => incoming.animate = true);
            } else {
                incoming.focusIdx = idx;
            }
        }
        curWs = w.workspace_id;
        curKey = key;
    }

    onWinChanged: refresh()
    Connections {
        target: Niri
        function onWindowsChanged() { root.refresh(); }
    }
    Component.onCompleted: refresh()

    visible: win !== null
    padding: 9
    animateWidth: false          // the strip animates its own width

    Item {
        id: viewport
        clip: true
        implicitHeight: Theme.pillHeight - 2
        implicitWidth: incoming.implicitWidth
        Behavior on implicitWidth {
            enabled: root.switching
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        // One tape: every window is a cell; only the focused one and its
        // two neighbours have width.
        component Strip: Row {
            id: strip
            property var entries: []
            property int focusIdx: -1
            property bool animate: true
            height: viewport.height

            Repeater {
                model: strip.entries
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property int rel: index - strip.focusIdx
                    readonly property bool shown: strip.focusIdx >= 0 && Math.abs(rel) <= 1
                    readonly property bool main: rel === 0
                    readonly property real labelW: main ? 7 + Math.min(label.implicitWidth, root.maxTextWidth) : 0
                    readonly property real gap: shown && rel < 1 && index < strip.entries.length - 1 ? 9 : 0

                    width: shown ? root.iconSize + labelW + gap : 0
                    height: strip.height
                    clip: true
                    opacity: shown ? (main ? 1 : 0.45) : 0
                    Behavior on width { enabled: strip.animate; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }
                    Behavior on opacity { enabled: strip.animate; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }

                    IconImage {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: root.iconSize
                        source: cell.modelData.icon
                        asynchronous: true
                    }
                    Text {
                        id: label
                        x: root.iconSize + 7
                        width: Math.min(implicitWidth, root.maxTextWidth)
                        anchors.verticalCenter: parent.verticalCenter
                        text: cell.modelData.name
                        elide: Text.ElideRight
                        color: Colors.surfaceText
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.Medium
                        opacity: cell.main ? 1 : 0
                        Behavior on opacity { enabled: strip.animate; NumberAnimation { duration: root.slideDur * 0.6; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        Strip { id: outgoing; opacity: 0 }
        Strip { id: incoming }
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
        onFinished: root.switching = false
    }
}
