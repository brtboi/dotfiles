import Quickshell
import Quickshell.Widgets
import QtQuick
import "../services"

// The focused workspace's tape: one pill per tiled window, in tape order
// (column by column, top to bottom within a column). The focused window's
// pill shows its icon + app name ("Firefox", not the tab title); the
// others are circles with a dimmed icon. Click a circle to focus it.
// A floating focused window shows alone.
//
// Moving focus within the workspace: the old pill shrinks to a circle and
// the new one grows its name (widths animate, so the row reflows by
// itself). Switching workspace slides the whole row up/down, or crossfades
// when the content didn't move (e.g. another monitor). Windows opening,
// closing or moving rebuild the row without animating.
Item {
    id: root

    readonly property var win: Niri.focusedWindow
    readonly property int maxTextWidth: 280
    readonly property int slideDur: 300
    readonly property int iconSize: 16

    property var curWs: null
    property string curKey: ""

    function appInfo(w) {
        const id = w.app_id ?? "";
        const entry = id ? DesktopEntries.heuristicLookup(id) : null;
        let name = entry?.name ?? "";
        if (!name && id) {
            const last = id.split(".").pop();
            name = last.charAt(0).toUpperCase() + last.slice(1);
        }
        return {
            id: w.id,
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
        const entries = list.map(appInfo);
        const key = entries.map(e => `${e.id}:${e.name}:${e.icon}`).join("|");
        const idx = entries.findIndex(e => e.id === w.id);

        if (curWs !== null && w.workspace_id !== curWs) {
            // Another workspace: old row out, new one in.
            const dy = Niri.focusShift.dy;
            swap.stop();
            outgoing.animate = false;
            outgoing.entries = incoming.entries;
            outgoing.focusIdx = incoming.focusIdx;
            incoming.animate = false;
            incoming.entries = entries;
            incoming.focusIdx = idx;
            swap.outY = -dy * Theme.pillHeight;
            swap.inY = dy * Theme.pillHeight;
            swap.slide = dy !== 0;
            swap.start();
            Qt.callLater(() => incoming.animate = true);
        } else if (key !== curKey) {
            incoming.animate = false;                    // rebuilt: no animation
            incoming.entries = entries;
            incoming.focusIdx = idx;
            Qt.callLater(() => incoming.animate = true);
        } else {
            incoming.focusIdx = idx;                     // animates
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
    implicitWidth: incoming.implicitWidth
    implicitHeight: Theme.pillHeight

    // One window: a circle, or a pill with the name when focused.
    component Cell: Item {
        id: cell
        required property var modelData
        required property int index
        property int focusIdx: -1
        property int count: 0
        property bool animate: false
        readonly property bool main: index === focusIdx
        readonly property real iconX: (Theme.pillHeight - root.iconSize) / 2
        readonly property real labelW: Math.min(label.implicitWidth, root.maxTextWidth)
        readonly property bool last: index === count - 1

        width: pill.width + (last ? 0 : Theme.gap)
        height: Theme.pillHeight

        Rectangle {
            id: pill
            height: parent.height
            width: cell.main ? cell.iconX + root.iconSize + 7 + cell.labelW + 11 : Theme.pillHeight
            Behavior on width { enabled: cell.animate; NumberAnimation { duration: root.slideDur; easing.type: Easing.OutCubic } }
            radius: height / 2
            clip: true
            color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
            border.width: 1
            border.color: Qt.alpha(Colors.outlineVariant, 0.5)

            IconImage {
                x: cell.iconX
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: root.iconSize
                source: cell.modelData.icon
                asynchronous: true
                opacity: cell.main ? 1 : 0.6
                Behavior on opacity { enabled: cell.animate; NumberAnimation { duration: root.slideDur } }
            }
            Text {
                id: label
                x: cell.iconX + root.iconSize + 7
                width: cell.labelW
                anchors.verticalCenter: parent.verticalCenter
                text: cell.modelData.name
                elide: Text.ElideRight
                color: Colors.surfaceText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
                opacity: cell.main ? 1 : 0
                Behavior on opacity { enabled: cell.animate; NumberAnimation { duration: root.slideDur * 0.6; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !cell.main
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(cell.modelData.id)])
            }
        }
    }

    component Strip: Row {
        id: strip
        property var entries: []
        property int focusIdx: -1
        property bool animate: true
        anchors.right: parent.right
        height: Theme.pillHeight

        Repeater {
            model: strip.entries
            delegate: Cell {
                focusIdx: strip.focusIdx
                count: strip.entries.length
                animate: strip.animate
            }
        }
    }

    Strip { id: outgoing; opacity: 0 }
    Strip { id: incoming }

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
