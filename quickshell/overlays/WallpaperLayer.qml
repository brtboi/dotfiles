import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// The wallpaper, drawn by the shell: one background-layer surface per
// screen. Because the image is ours, changing it is
// instant: Wallpaper.current changes, the new image loads into the spare
// slot and crossfades in (or appears at once when the picker covers this
// screen, which then fades away onto it: Wallpaper.shown()).
//
// It shows the original image with the crop math first, then swaps to
// wallpaper.py's per-screen render (exact screen pixels, less memory) once
// that's written; that swap is the same picture, so it's instant.
// Nothing animates afterwards, so it costs nothing while idle.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property var modelData
        readonly property string name: modelData?.name ?? ""

        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell-background"
        color: "black"

        readonly property var noCrop: ({ x: 0.5, y: 0.5, zoom: 1 })
        readonly property var crop: Wallpaper.crops[Wallpaper.current] ?? noCrop
        readonly property var render: Wallpaper.renders[name]
        function sameCrop(a, b) {
            return !!a && !!b && Math.abs(a.x - b.x) < 1e-6 && Math.abs(a.y - b.y) < 1e-6
                && Math.abs(a.zoom - b.zoom) < 1e-6;
        }
        readonly property var adjust: Wallpaper.adjusts[Wallpaper.current] ?? null
        readonly property bool useRender: !!render && render.src === Wallpaper.current
            && sameCrop(render.crop, crop) && Wallpaper.sameAdjust(render.adjust, adjust) && !!render.file
        // Before the render exists: the picker's ≤4608 px copy (much faster
        // to decode than a 10800 px original; same pixels on screen).
        // An edited wallpaper (rotated, recolored...) can only be shown from
        // its render: until wallpaper.py writes it, keep what's up (the
        // picker stays over it until then).
        readonly property string wantPath: useRender ? render.file
            : Wallpaper.isPlain(adjust) ? Wallpaper.previewOf(Wallpaper.current) : ""
        readonly property string wantKey: wantPath + (useRender ? "" : `|${crop.x}|${crop.y}|${crop.zoom}`)
        onWantKeyChanged: Qt.callLater(update)
        Component.onCompleted: update()

        property int front: 0
        property string shownKey: ""
        property var pending: null
        function slot(i) { return i === 0 ? slotA : slotB; }

        function update() {
            notifyTimer.stop();     // a pending "shown" from an older picture must not fire
            if (!wantPath) return;
            if (wantKey === shownKey) { notify(); return; }
            shownKey = wantKey;
            const cur = slot(front), next = slot(1 - front);
            fade.stop();
            next.opacity = 0;
            next.z = 2; cur.z = 1;
            next.src = Wallpaper.current;
            next.crop = useRender ? noCrop : crop;
            pending = next;
            if (next.path === wantPath && next.loaded) reveal(next);
            else if (cur.path === wantPath && cur.loaded) {   // e.g. original -> preview copy of it
                pending = null; next.path = ""; cur.src = Wallpaper.current; notify();
            }
            else next.path = wantPath;
        }
        function reveal(s) {
            if (s !== pending) return;
            pending = null;
            const cur = slot(front);
            const covered = Wallpaper.open && Wallpaper.output === name;
            front = s === slotA ? 0 : 1;
            if (covered || !cur.loaded || cur.src === s.src) {   // hidden, first image, or same picture
                s.opacity = 1;
                done();
            } else {
                fade.target = s;
                fade.start();
            }
        }
        function done() {
            const old = slot(1 - front);
            old.path = "";       // free its memory
            old.opacity = 0;
            notify();
        }
        function notify() { notifyTimer.restart(); }
        // A frame later, so the new image is really on screen.
        // Only for the picture that's set (the picker closes on this, and
        // closing early showed the old wallpaper before the new faded in).
        Timer {
            id: notifyTimer
            interval: 50
            onTriggered: {
                const f = win.slot(win.front);
                if (!win.pending && f.loaded && f.src === Wallpaper.current && f.opacity === 1) Wallpaper.shown(win.name);
            }
        }

        NumberAnimation {
            id: fade
            property: "opacity"
            to: 1
            duration: 450
            easing.type: Easing.InOutCubic
            onFinished: win.done()
        }

        Slot { id: slotA }
        Slot { id: slotB }

        component Slot: Item {
            id: s
            property string path: ""
            property string src: ""      // the wallpaper this shows (render or original)
            property var crop: win.noCrop
            readonly property bool loaded: img.status === Image.Ready && path !== ""
            readonly property var b: Wallpaper.box(img.implicitWidth, img.implicitHeight, width, height, crop)
            readonly property real k: width / b.w
            anchors.fill: parent
            opacity: 0

            Image {
                id: img
                source: s.path ? "file://" + s.path : ""
                // Renders are screen-sized; originals capped (the galaxy is 10800 px).
                sourceSize: Qt.size(4608, 4608)
                asynchronous: true
                cache: true      // the picker reuses this decoded render on open
                smooth: true
                mipmap: s.crop.zoom > 1.001 || s.path.indexOf("/.cache/wallpaper/") < 0
                width: implicitWidth * s.k
                height: implicitHeight * s.k
                x: -s.b.x * s.k
                y: -s.b.y * s.k
                onStatusChanged: if (status === Image.Ready && s.path !== "") win.reveal(s)
            }
        }
    }
}
