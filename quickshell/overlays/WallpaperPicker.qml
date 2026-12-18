import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import "../components"
import "../services"

// The wallpaper picker (Super+Shift+W, "wallpaper" in the launcher; state
// in services/Wallpaper.qml). Windows fade away to the desktop: the whole
// screen becomes the highlighted wallpaper, exactly as it will be set
// (same crop), with a frosted strip of thumbnails at the bottom.
//
//   Left / Right (or click)  browse, crossfading the preview
//   drag / scroll            move / zoom the crop (remembered per image)
//   R                        reset the crop
//   Enter                    set it (and recolor everything from it)
//   Esc, click on the bar... cancel
//
// Same surface model as the other overlays: 1x1 while closed, full screen
// while open. The strip's blur is our own (MultiEffect over the preview),
// since niri's blur only sees what's behind our surface.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === Wallpaper.output) ?? Quickshell.screens[0]
    readonly property real sw: targetScreen?.width ?? 1280
    readonly property real sh: targetScreen?.height ?? 800
    // Wait for the first image so the fade never shows black, then stay up
    // until closed (while stepping fast both slots can be loading at once;
    // that used to fade the picker out and show the windows).
    property bool appeared: false     // set by Slot.onReadyChanged, cleared on close
    readonly property bool want: Wallpaper.open && (appeared || Wallpaper.files.length === 0)
    readonly property bool shown: Wallpaper.open || progress > 0

    screen: targetScreen
    anchors { top: true; left: true }
    implicitWidth: shown ? sw : 1
    implicitHeight: shown ? sh : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.keyboardFocus: Wallpaper.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real progress: want ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: win.want ? 260 : 220
            easing.type: win.want ? Easing.OutCubic : Easing.OutCubic
        }
    }

    // ---------- the full-screen preview: two slots that crossfade ----------
    property int front: 0
    function showPath(p) {
        const cur = front === 0 ? slotA : slotB;
        if (cur.path === p) return;
        // The front picture hasn't finished loading/fading in yet: replace
        // it, so the last picture that did load stays visible behind.
        if (cur.pending) { cur.fadeFrom(p, true); return; }
        const next = front === 0 ? slotB : slotA;
        next.z = 2; cur.z = 1;
        next.fadeFrom(p, win.progress > 0);
        front = 1 - front;
    }
    readonly property var frontSlot: front === 0 ? slotA : slotB
    Connections {
        target: Wallpaper
        function onSelectedChanged() { if (Wallpaper.selected) win.showPath(Wallpaper.selected); }
        function onOpenChanged() {
            if (!Wallpaper.open) { win.appeared = false; return; }
            keys.forceActiveFocus();
            if (Wallpaper.selected) win.showPath(Wallpaper.selected);
            if (win.frontSlot.ready) win.appeared = true;   // reopened on a loaded picture
        }
    }

    Item {
        id: preview
        width: win.sw
        height: win.sh
        visible: win.shown
        opacity: win.progress
        clip: true

        Rectangle { anchors.fill: parent; color: "black" }
        Slot { id: slotA }
        Slot { id: slotB }

        // Keep every picture decoded while open (same source + sourceSize
        // as the slots, so theirs come straight from Qt's pixmap cache and
        // switching is instant). ~40 MB each; dropped on close.
        Repeater {
            model: Wallpaper.open ? Wallpaper.files : []
            delegate: Image {
                required property string modelData
                visible: false
                source: "file://" + Wallpaper.previewOf(modelData)
                sourceSize: Qt.size(4608, 4608)
                asynchronous: true
                cache: true
            }
        }
    }

    component Slot: Item {
        id: slot
        property string path: ""
        property string src: ""         // what's drawn: Wallpaper.previewOf(path) when it was picked
        readonly property bool ready: img.status === Image.Ready && path !== ""
        onReadyChanged: if (ready && Wallpaper.open) win.appeared = true
        readonly property var crop: Wallpaper.cropFor(path)
        readonly property var b: Wallpaper.box(img.implicitWidth, img.implicitHeight, width, height, crop)
        readonly property real s: width / b.w     // image px -> screen px
        readonly property alias imageWidth: img.implicitWidth
        readonly property alias imageHeight: img.implicitHeight
        property bool pending: false
        width: win.sw
        height: win.sh

        // Fade in only once *this* image has loaded: the slot may still hold
        // the picture from two steps ago, which used to flash up.
        function fadeFrom(p, animate) {
            fade.stop();
            opacity = 0;
            const same = path === p && ready;
            pending = animate;              // before src: a cached image is Ready at once
            path = p;
            src = Wallpaper.previewOf(p);
            if (!animate) opacity = 1;
            else if (same) fade.start();
            else Qt.callLater(slot.startIfLoaded);
        }
        // From one cached picture to another the status stays Ready (no
        // statusChanged), so check once the new source is set.
        function startIfLoaded() {
            if (pending && img.status === Image.Ready && !fade.running && opacity === 0) fade.start();
        }
        NumberAnimation { id: fade; target: slot; property: "opacity"; to: 1; duration: 160; easing.type: Easing.OutCubic
                          onFinished: slot.pending = false }

        Image {
            id: img
            source: slot.src ? "file://" + slot.src : ""
            // Enough pixels for the screen (and a bit of zoom), not the
            // 10800 px original.
            sourceSize: Qt.size(4608, 4608)
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            width: implicitWidth * slot.s
            height: implicitHeight * slot.s
            x: -slot.b.x * slot.s
            y: -slot.b.y * slot.s
            onStatusChanged: if (status === Image.Ready && slot.pending && slot.path !== "") fade.start()
        }
    }

    // ---------- crop: drag to move, scroll to zoom ----------
    MouseArea {
        id: cropArea
        anchors.fill: preview
        enabled: Wallpaper.open
        acceptedButtons: Qt.LeftButton
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        property var startCrop
        onPressed: m => { keys.forceActiveFocus(); start = Qt.point(m.x, m.y); startCrop = Wallpaper.cropFor(Wallpaper.selected); }
        onPositionChanged: m => {
            if (!pressed) return;
            const f = win.frontSlot;
            const iw = f.imageWidth, ih = f.imageHeight;
            if (iw <= 0) return;
            const c = { x: startCrop.x - (m.x - start.x) / (iw * f.s),
                        y: startCrop.y - (m.y - start.y) / (ih * f.s), zoom: startCrop.zoom };
            Wallpaper.setCrop(Wallpaper.selected, Wallpaper.clamped(iw, ih, win.sw, win.sh, c));
        }
        onWheel: w => win.zoomAt(Math.pow(1.12, w.angleDelta.y / 120), w.x, w.y)
    }
    // Zoom by k keeping the image point under (px, py) where it is.
    function zoomAt(k, px, py) {
        const f = frontSlot;
        const iw = f.imageWidth, ih = f.imageHeight;
        if (iw <= 0 || !Wallpaper.selected) return;
        const c = Wallpaper.cropFor(Wallpaper.selected);
        const z = Math.min(Wallpaper.maxZoom, Math.max(1, c.zoom * k));
        const ax = f.b.x + px / f.s, ay = f.b.y + py / f.s;   // image point under the pointer
        const s2 = f.s * z / c.zoom;
        const nb = Wallpaper.box(iw, ih, sw, sh, { x: c.x, y: c.y, zoom: z });
        const nx = ax - px / s2 + nb.w / 2, ny = ay - py / s2 + nb.h / 2;
        Wallpaper.setCrop(Wallpaper.selected, Wallpaper.clamped(iw, ih, sw, sh, { x: nx / iw, y: ny / ih, zoom: z }));
    }

    // ---------- keys ----------
    // Esc closes no matter which item has focus (a click on the strip
    // could take it from `keys`).
    Shortcut {
        sequences: ["Escape"]
        enabled: Wallpaper.open
        context: Qt.WindowShortcut
        onActivated: Wallpaper.hide()
    }
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            switch (e.key) {
            case Qt.Key_Left: Wallpaper.step(-1); break;
            case Qt.Key_Right: case Qt.Key_Tab: Wallpaper.step(1); break;
            case Qt.Key_Backtab: Wallpaper.step(-1); break;
            case Qt.Key_Home: Wallpaper.select(0); break;
            case Qt.Key_End: Wallpaper.select(Wallpaper.files.length - 1); break;
            case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: Wallpaper.apply(); break;
            case Qt.Key_Escape: Wallpaper.hide(); break;
            case Qt.Key_R: Wallpaper.resetCrop(); break;
            case Qt.Key_Plus: case Qt.Key_Equal: win.zoomAt(1.12, win.sw / 2, win.sh / 2); break;
            case Qt.Key_Minus: win.zoomAt(1 / 1.12, win.sw / 2, win.sh / 2); break;
            default: e.accepted = false;
            }
        }
    }

    // ---------- the strip ----------
    readonly property int thumbW: 168
    readonly property int thumbH: Math.round(thumbW * sh / sw)
    Item {
        id: card
        visible: win.shown
        width: Math.min(win.sw - 80, Math.max(620, Wallpaper.files.length * (win.thumbW + 10) - 10 + 32))
        height: body.implicitHeight + 32
        x: Math.round((win.sw - width) / 2)
        y: Math.round(win.sh - height - 28 + (1 - win.progress) * 40)
        // Get out of the way while you're dragging the crop.
        opacity: Math.min(1, win.progress * 1.4) * (cropArea.pressed ? 0.15 : 1)
        Behavior on opacity { enabled: win.progress === 1; NumberAnimation { duration: 160 } }

        // Frosted: the preview behind the card, blurred, in the card's shape.
        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            sourceItem: preview
            sourceRect: Qt.rect(card.x, card.y, card.width, card.height)
            visible: false
        }
        Rectangle { id: shape; anchors.fill: parent; radius: 26; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            source: behind
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: 0.4
            maskEnabled: true
            maskSource: shape
        }
        Glass { anchors.fill: parent; radius: 26; tintOpacity: 0.55 }

        // Clicks on the card don't reach the crop area.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }

        Column {
            id: body
            x: 16; y: 16
            width: card.width - 32
            spacing: 12

            Item {
                width: parent.width
                height: 36
                Label {
                        anchors.verticalCenter: parent.verticalCenter
                        secondary: true
                        font.features: { "tnum": 1 }
                        text: {
                            const f = win.frontSlot;
                            const c = Wallpaper.cropFor(Wallpaper.selected);
                            const parts = [`${Wallpaper.index + 1} of ${Wallpaper.files.length}`];
                            if (f.imageWidth > 0) {
                                const aspectOff = Math.abs(f.imageWidth / f.imageHeight - win.sw / win.sh) > 0.02;
                                if (c.zoom > 1.001) parts.push(`${Math.round(c.zoom * 100)}%`);
                                if (aspectOff || c.zoom > 1.001) parts.push("drag to move · scroll to zoom · R reset");
                            }
                            if (Wallpaper.selected === Wallpaper.current) parts.push("current");
                            return parts.join("  ·  ");
                        }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    StripButton { text: "Cancel"; hint: "Esc"; onActivated: Wallpaper.hide() }
                    StripButton {
                        text: Wallpaper.applying ? "Setting…" : "Set wallpaper"
                        hint: "Enter"
                        accent: true
                        onActivated: Wallpaper.apply()
                    }
                }
            }

            ListView {
                id: strip
                width: parent.width
                height: win.thumbH + 8
                orientation: ListView.Horizontal
                spacing: 10
                clip: true
                model: Wallpaper.files
                currentIndex: Wallpaper.index
                highlightMoveDuration: 260
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: (width - win.thumbW) / 2
                preferredHighlightEnd: (width + win.thumbW) / 2
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                focus: false

                delegate: Item {
                    id: th
                    required property string modelData
                    required property int index
                    readonly property bool sel: index === Wallpaper.index
                    width: win.thumbW
                    height: win.thumbH + 8

                    Rectangle {
                        id: frame
                        anchors.centerIn: parent
                        width: win.thumbW
                        height: win.thumbH
                        radius: 14
                        color: Colors.surfaceContainerHigh
                        scale: th.sel ? 1 : (hover.containsMouse ? 0.96 : 0.92)
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        Image {
                            id: timg
                            anchors.fill: parent
                            anchors.margins: 3
                            source: "file://" + th.modelData
                            sourceSize: Qt.size(win.thumbW * 2, win.thumbW * 2)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: false
                        }
                        Rectangle { id: tmask; anchors.fill: timg; radius: 11; visible: false; layer.enabled: true }
                        MultiEffect {
                            anchors.fill: timg
                            source: timg
                            maskEnabled: true
                            maskSource: tmask
                            opacity: th.sel || hover.containsMouse ? 1 : 0.7
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                        }
                        // Selection ring.
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: "transparent"
                            border.width: 2
                            border.color: th.sel ? Colors.primary : "transparent"
                            Behavior on border.color { ColorAnimation { duration: 180 } }
                        }
                        // The one that's set now.
                        Rectangle {
                            visible: th.modelData === Wallpaper.current
                            anchors { right: parent.right; top: parent.top; margins: 8 }
                            width: 20; height: 20; radius: 10
                            color: Colors.primary
                            MaterialIcon { anchors.centerIn: parent; icon: "check"; size: 14; color: Colors.primaryText }
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { keys.forceActiveFocus(); th.sel ? Wallpaper.apply() : Wallpaper.select(th.index); }
                    }
                }
            }
        }
    }

    component StripButton: Rectangle {
        id: btn
        property string text
        property string hint: ""
        property bool accent: false
        signal activated()
        width: content.implicitWidth + 32
        height: 36
        radius: 18
        readonly property color fg: accent ? Colors.primaryText : Colors.surfaceText
        color: accent ? Colors.primary : Qt.alpha(Colors.surfaceText, 0.08)
        Behavior on color { ColorAnimation { duration: 180 } }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: btn.fg
            opacity: ma.pressed ? 0.16 : ma.containsMouse ? 0.10 : 0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 8
            Label { text: btn.text; color: btn.fg; font.pixelSize: 13 }
            Label { text: btn.hint; color: btn.fg; opacity: 0.6; font.pixelSize: 12; visible: btn.hint !== "" }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { keys.forceActiveFocus(); btn.activated(); }
        }
    }
}
