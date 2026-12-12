import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// "Where did my window go?" When the focused window's column moves along
// the tape (Mod+Alt+Left/Right, Mod+Alt+1..9), a glass strip appears under
// the bar on that monitor: one tile per column in tape order (the column's
// top window's icon), the moved one highlighted and sliding into its new
// slot. Fades out shortly after the last move. Useful mostly when the
// window is full width, where the screen looks identical either way.
//
// Like the notification pop-ups: one window per monitor, always mapped
// and 1x1 px while idle (hiding or moving layer surfaces trips the Qt
// Wayland screen crash), click-through, above fullscreen windows.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root

        required property ShellScreen modelData
        screen: modelData
        readonly property bool active: modelData.name === Ui.focusedOutput()

        property bool showing: false
        property real shown: showing ? 1 : 0
        Behavior on shown { NumberAnimation { duration: root.showing ? 140 : 260; easing.type: Easing.OutCubic } }
        readonly property bool busy: shown > 0 || showing

        anchors { top: true; left: true; right: true }
        margins { top: Theme.barHeight + 10 }
        implicitHeight: busy ? 80 : 1
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-osd"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        BackgroundEffect.blurRegion: Region {
            item: root.busy && root.shown > 0.1 ? card : null
            radius: card.radius
            width: 1; height: 1    // never empty (see DESIGN.md)
        }

        readonly property int tile: 34
        readonly property int pad: 8

        // Columns of the focused workspace, keyed by their top window.
        ListModel { id: cols }
        property var focusKey: null

        function rebuild() {
            const f = Niri.focusedWindow;
            if (!f) return false;
            const byCol = {};
            for (const k in Niri.windows) {
                const w = Niri.windows[k];
                const p = w.layout?.pos_in_scrolling_layout;
                if (w.workspace_id !== f.workspace_id || !p) continue;
                if (!byCol[p[0]] || p[1] < byCol[p[0]].row) byCol[p[0]] = { row: p[1], w };
            }
            const order = Object.keys(byCol).map(Number).sort((a, b) => a - b).map(c => byCol[c].w);
            const fp = f.layout?.pos_in_scrolling_layout;
            focusKey = fp ? byCol[fp[0]]?.w.id ?? null : null;

            // Same columns as before: move rows so the change animates.
            // Otherwise (a different set): rebuild outright.
            const keys = order.map(w => w.id);
            let same = cols.count === keys.length;
            for (let i = 0; same && i < cols.count; i++) same = keys.includes(cols.get(i).wid);
            if (same) {
                keys.forEach((k, to) => {
                    for (let i = 0; i < cols.count; i++)
                        if (cols.get(i).wid === k) { if (i !== to) cols.move(i, to, 1); break; }
                });
            } else {
                cols.clear();
                for (const w of order) cols.append({ wid: w.id, icon: iconFor(w) });
            }
            return true;
        }

        function iconFor(w) {
            const e = w.app_id ? DesktopEntries.heuristicLookup(w.app_id) : null;
            return Quickshell.iconPath(e?.icon || w.app_id || "", "application-x-executable");
        }

        // Kept in step quietly (a beat behind niri) while hidden, so a move
        // has the old order to slide from. columnMoved arrives first.
        Timer { id: passive; interval: 80; onTriggered: if (!root.showing) root.rebuild() }
        Connections {
            target: Niri
            function onWindowsChanged() { if (root.active) passive.restart(); }
            function onFocusedWindowIdChanged() { if (root.active) passive.restart(); }
            function onColumnMoved() {
                if (!root.active || !root.rebuild()) return;
                root.showing = true;
                hide.restart();
            }
        }
        Timer { id: hide; interval: 1100; onTriggered: root.showing = false }

        Item {
            id: card
            readonly property real radius: height / 2
            anchors.horizontalCenter: parent.horizontalCenter
            width: strip.contentWidth + root.pad * 2
            height: root.tile + root.pad * 2
            opacity: root.shown
            scale: 0.94 + 0.06 * root.shown
            visible: root.busy

            Glass {
                anchors.fill: parent
                radius: parent.radius
            }

            ListView {
                id: strip
                x: root.pad
                y: root.pad
                width: contentWidth
                height: root.tile
                orientation: ListView.Horizontal
                interactive: false
                spacing: 6
                model: cols

                move: Transition { NumberAnimation { property: "x"; duration: 220; easing.type: Easing.OutCubic } }
                moveDisplaced: Transition { NumberAnimation { property: "x"; duration: 220; easing.type: Easing.OutCubic } }

                delegate: Rectangle {
                    required property int wid
                    required property string icon
                    readonly property bool focused: wid === root.focusKey
                    width: root.tile
                    height: root.tile
                    radius: 10
                    color: focused ? Qt.alpha(Colors.primary, 0.28) : Qt.alpha(Colors.surfaceContainerHighest, 0.55)
                    border.width: focused ? 2 : 0
                    border.color: Colors.primary
                    z: focused ? 1 : 0

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 20
                        source: parent.icon
                        asynchronous: true
                        opacity: parent.focused ? 1 : 0.55
                    }
                }
            }
        }
    }
}
