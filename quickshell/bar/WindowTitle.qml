import Quickshell
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// Icon + name of the focused window's application ("Firefox", not the tab title).
// Text stays left-aligned; the pill snaps quickly to the new width.
// The text slides only when the screen content actually moves (niri
// scrolled the column strip, or switched workspace), in the same direction
// the content moved. Otherwise it crossfades in place.
Pill {
    id: root

    readonly property var win: Niri.focusedWindow
    readonly property int maxTextWidth: 360
    readonly property int slideDur: 300
    readonly property int resizeDur: 140

    property var prevId: null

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

    onWinChanged: {
        if (!win) { prevId = null; return; }
        const info = appInfo(win);

        if (win.id === prevId) {
            incoming.name = info.name;
            incoming.icon = info.icon;
            return;
        }
        prevId = win.id;

        const dx = Niri.focusShift.dx, dy = Niri.focusShift.dy;

        swap.stop();
        outgoing.name = incoming.name;
        outgoing.icon = incoming.icon;
        incoming.name = info.name;
        incoming.icon = info.icon;

        // Content moves opposite to focus: old text exits toward -dir,
        // new text enters from +dir.
        const w = Math.max(incoming.implicitWidth, outgoing.implicitWidth) + 8;
        const h = viewport.height;
        swap.outX = -dx * w;  swap.outY = -dy * h;
        swap.inX  =  dx * w;  swap.inY  =  dy * h;
        swap.slide = dx !== 0 || dy !== 0;
        swap.start();
    }

    visible: win !== null
    padding: 9
    animateWidth: false          // the viewport below animates instead

    Item {
        id: viewport
        clip: true
        implicitHeight: Theme.pillHeight - 2
        implicitWidth: Math.min(incoming.implicitWidth, root.maxTextWidth)
        Behavior on implicitWidth { NumberAnimation { duration: root.resizeDur; easing.type: Easing.OutCubic } }

        // App icon + name, moved as one unit by the animation.
        component Slot: Item {
            id: slot
            property string name
            property string icon
            width: Math.min(implicitWidth, root.maxTextWidth)
            height: viewport.height
            implicitWidth: img.width + 7 + label.implicitWidth

            IconImage {
                id: img
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 16
                source: slot.icon
                asynchronous: true
            }
            Text {
                id: label
                anchors.left: img.right
                anchors.leftMargin: 7
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: slot.name
                elide: Text.ElideRight
                color: Colors.surfaceText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
            }
        }

        Slot { id: outgoing; opacity: 0 }
        Slot { id: incoming }
    }

    ParallelAnimation {
        id: swap
        property real outX: 0
        property real outY: 0
        property real inX: 0
        property real inY: 0
        property bool slide: false
        readonly property int dur: slide ? root.slideDur : 180

        NumberAnimation { target: outgoing; property: "x"; from: 0; to: swap.outX; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: outgoing; property: "y"; from: 0; to: swap.outY; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: outgoing; property: "opacity"; from: 1; to: 0; duration: swap.slide ? swap.dur : 120; easing.type: swap.slide ? Easing.InQuad : Easing.OutCubic }

        NumberAnimation { target: incoming; property: "x"; from: swap.inX; to: 0; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: incoming; property: "y"; from: swap.inY; to: 0; duration: swap.dur; easing.type: Easing.OutCubic }
        NumberAnimation { target: incoming; property: "opacity"; from: swap.slide ? 1 : 0; to: 1; duration: swap.dur; easing.type: Easing.OutCubic }
    }
}
