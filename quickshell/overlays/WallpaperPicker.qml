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
//   E                        edit (Esc/E done). Up/Down pick a row:
//                            brightness / contrast / saturation / warmth
//                            (Left/Right change, Shift fine, 0 resets),
//                            crop (Left/Right zoom; drag the picture to
//                            move, scroll to zoom, Alt+arrows pan), and
//                            rotate/flip/reset (Left/Right pick, Space).
//                            [ ] rotate, F flip, R resets everything
//   Ctrl+Z, Ctrl+Y           undo / redo (per image, crop included)
//   Enter                    set it (and recolor everything from it)
//   Esc                      leave edit mode, then cancel
//
// The swatches in the strip are the colors the shell would take from the
// highlighted picture, live as it's cropped and edited.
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
    property bool appeared: false     // set when the first layer shows, cleared on close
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

    // ---------- the full-screen preview: one layer per picture ----------
    // Every picture is loaded while open, so a step never waits on disk.
    // The new one goes on top, invisible, and fades in over whatever is
    // showing right now (even mid-fade); once it's opaque, the layers under
    // it are hidden. Pressing fast just stacks fades: no jumps back to an
    // old picture, no dip to black.
    // The strip's colors follow the highlighted picture, but only here:
    // recoloring the whole shell on every step stalled ~200 ms (the bar,
    // hidden under us, gets no frame callbacks). Everything else changes
    // once, on Enter.
    QtObject {
        id: pal
        readonly property var p: Wallpaper.shownPalette
        readonly property color primary: p.primary ?? Colors.primary
        readonly property color primaryText: p.onPrimary ?? Colors.primaryText
        readonly property color surfaceContainerHigh: p.surfaceContainerHigh ?? Colors.surfaceContainerHigh
        readonly property color glassTint: p.glassTint ?? Colors.glassTint
    }

    property int topZ: 0
    // Load order (Qt decodes one image at a time): the picture you're on,
    // then the strip's thumbnails, then the other pictures (`preload`).
    property int thumbsLoaded: 0
    property bool preload: false
    onThumbsLoadedChanged: if (thumbsLoaded >= Wallpaper.files.length) preload = true
    Timer { running: Wallpaper.open && !win.preload; interval: 1500; onTriggered: win.preload = true }
    property var frontSlot: null       // the selected picture's layer (crop math, info label)
    function layerFor(p) {
        for (let i = 0; i < layers.count; i++) {
            const l = layers.itemAt(i);
            if (l && l.path === p) return l;
        }
        return null;
    }
    function showPath(p, animate) {
        const l = layerFor(p);
        if (!l) return;
        if (frontSlot === l && l.opacity > 0) return;
        frontSlot = l;
        l.z = ++topZ;
        l.reveal(animate);
    }
    function hideBelow(l) {
        for (let i = 0; i < layers.count; i++) {
            const o = layers.itemAt(i);
            if (o && o !== l && o.z < l.z) { o.fade.stop(); o.opacity = 0; }
        }
    }
    Connections {
        target: Wallpaper
        function onSelectedChanged() { if (Wallpaper.open && Wallpaper.selected) win.showPath(Wallpaper.selected, win.progress > 0); }
        function onOpenChanged() {
            if (!Wallpaper.open) { win.appeared = false; win.frontSlot = null; win.preload = false; win.thumbsLoaded = 0; return; }
            keys.forceActiveFocus();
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
        // Model kept while fading out after close, so the picture stays.
        Repeater {
            id: layers
            model: win.shown ? Wallpaper.files : []
            delegate: Layer {}
            onItemAdded: (i, item) => {
                if (Wallpaper.open && item.path === Wallpaper.selected) win.showPath(item.path, false);
            }
        }
    }

    component Layer: Item {
        id: layer
        required property string modelData
        readonly property string path: modelData
        // The current wallpaper opens instantly: the background layer has its
        // screen-sized render decoded (shared through Qt's pixmap cache), so
        // show that until our own copy (needed for cropping) has loaded.
        readonly property var render: path === Wallpaper.current ? Wallpaper.renders[Wallpaper.output] ?? null : null
        readonly property bool quickOk: !!render && render.src === path && !!render.crop
            && Wallpaper.sameCrop(render.crop, crop) && Wallpaper.sameAdjust(render.adjust, adj)
        readonly property bool ready: img.status === Image.Ready || (quickOk && quick.status === Image.Ready)
        readonly property var crop: Wallpaper.cropFor(path)
        readonly property var adj: Wallpaper.adjustFor(path)
        // Flipped, then rotated clockwise; the crop is relative to that.
        readonly property bool sideways: adj.rotate === 90 || adj.rotate === 270
        readonly property real imageWidth: sideways ? img.implicitHeight : img.implicitWidth
        readonly property real imageHeight: sideways ? img.implicitWidth : img.implicitHeight
        readonly property var b: Wallpaper.box(imageWidth, imageHeight, width, height, crop)
        readonly property real s: width / b.w     // image px -> screen px
        readonly property alias fade: fadeAnim
        property bool pending: false    // waiting to load before fading in
        property bool animatePending: true
        // Fixed when created: if the previews list arrives later, a picture
        // on screen mustn't reload (it would blank out).
        property string src: ""
        function load() { if (!src) src = Wallpaper.previewOf(path); }
        Component.onCompleted: if (win.preload || path === Wallpaper.selected) load()
        Connections { target: win; function onPreloadChanged() { if (win.preload) layer.load(); } }
        width: win.sw
        height: win.sh
        opacity: 0
        // Kept in the scene at opacity 0 so its texture is uploaded right
        // after loading, not on the step that first shows it.
        visible: true

        function reveal(animate) {
            load();                     // stepped here before preloading reached it
            fadeAnim.stop();
            opacity = 0;
            if (!ready) { pending = true; animatePending = animate; return; }
            start(animate);
        }
        function start(animate) {
            pending = false;
            win.appeared = true;
            if (animate) fadeAnim.start();
            else { opacity = 1; win.hideBelow(layer); }
        }
        onReadyChanged: if (ready && pending && win.frontSlot === layer) start(animatePending)

        NumberAnimation {
            id: fadeAnim
            target: layer; property: "opacity"; to: 1
            duration: 160; easing.type: Easing.OutCubic
            onFinished: win.hideBelow(layer)
        }

        Image {
            id: quick
            anchors.fill: parent
            visible: layer.quickOk && img.status !== Image.Ready
            source: layer.quickOk ? "file://" + layer.render.file : ""
            sourceSize: Qt.size(4608, 4608)    // = WallpaperLayer's, so it's the same cache entry
            asynchronous: true
            cache: true
            smooth: true
        }
        Image {
            id: img
            // A ≤4608 px copy for big originals (Wallpaper.previews). Drawn
            // through `fx` (the edits), so not itself.
            source: layer.src ? "file://" + layer.src : ""
            sourceSize: Qt.size(4608, 4608)
            asynchronous: true
            cache: false
            smooth: true
            // No mipmaps: building them for a 4608 px picture stalled the
            // first frame it showed; at ≤1.5x downscale linear is fine.
            mipmap: false
            visible: false
        }
        // The edited image, scaled/positioned by the crop: the rotated frame,
        // with the picture rotated (then, inside, flipped) in its middle.
        Item {
            x: -layer.b.x * layer.s
            y: -layer.b.y * layer.s
            width: layer.imageWidth * layer.s
            height: layer.imageHeight * layer.s
            visible: img.status === Image.Ready
            Item {
                anchors.centerIn: parent
                width: img.implicitWidth * layer.s
                height: img.implicitHeight * layer.s
                rotation: layer.adj.rotate
                ShaderEffect {
                    id: fx
                    anchors.fill: parent
                    transform: Scale { origin.x: fx.width / 2; origin.y: fx.height / 2; xScale: layer.adj.flip ? -1 : 1 }
                    property var source: img
                    property real brightness: layer.adj.brightness
                    property real contrast: layer.adj.contrast
                    property real saturation: layer.adj.saturation
                    property real warmth: layer.adj.warmth
                    fragmentShader: Qt.resolvedUrl("../shaders/adjust.frag.qsb")
                }
            }
        }
    }

    // ---------- crop: drag to move, scroll to zoom ----------
    MouseArea {
        id: cropArea
        anchors.fill: preview
        enabled: Wallpaper.open && Wallpaper.editing     // cropping is part of edit mode
        acceptedButtons: Qt.LeftButton
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        property var startCrop
        onPressed: m => { keys.forceActiveFocus(); start = Qt.point(m.x, m.y); startCrop = Wallpaper.cropFor(Wallpaper.selected); }
        onPositionChanged: m => {
            if (!pressed) return;
            const f = win.frontSlot;
            if (!f) return;
            const iw = f.imageWidth, ih = f.imageHeight;
            if (iw <= 0) return;
            const c = { x: startCrop.x - (m.x - start.x) / (iw * f.s),
                        y: startCrop.y - (m.y - start.y) / (ih * f.s), zoom: startCrop.zoom };
            Wallpaper.setCrop(Wallpaper.selected, Wallpaper.clamped(iw, ih, win.sw, win.sh, c));
        }
        onWheel: w => win.zoomAt(Math.pow(1.12, w.angleDelta.y / 120), w.x, w.y)
    }
    // Move the crop by (dx, dy) screen px.
    function pan(dx, dy) {
        const f = frontSlot;
        if (!f || f.imageWidth <= 0 || !Wallpaper.selected) return;
        const c = Wallpaper.cropFor(Wallpaper.selected);
        const iw = f.imageWidth, ih = f.imageHeight;
        Wallpaper.setCrop(Wallpaper.selected, Wallpaper.clamped(iw, ih, sw, sh,
            { x: c.x + dx / (iw * f.s), y: c.y + dy / (ih * f.s), zoom: c.zoom }));
    }
    // Zoom by k keeping the image point under (px, py) where it is.
    function zoomAt(k, px, py) {
        const f = frontSlot;
        if (!f) return;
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
        onActivated: Wallpaper.editing ? Wallpaper.editing = false : Wallpaper.hide()
    }
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
            if (ctrl) {
                if (e.key === Qt.Key_Z && !shift) Wallpaper.undo();
                else if (e.key === Qt.Key_Y || e.key === Qt.Key_Z) Wallpaper.redo();
                else e.accepted = false;
                return;
            }
            if (Wallpaper.editing) {
                const fine = shift ? 0.01 : 0.05;
                const row = Wallpaper.control, n = Wallpaper.controls.length;
                const alt = e.modifiers & Qt.AltModifier;
                // Alt+arrows: pan the crop (by 5% of the screen).
                if (alt && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(e.key)) {
                    const dx = e.key === Qt.Key_Left ? -1 : e.key === Qt.Key_Right ? 1 : 0;
                    const dy = e.key === Qt.Key_Up ? -1 : e.key === Qt.Key_Down ? 1 : 0;
                    win.pan(dx * win.sw * 0.05, dy * win.sh * 0.05);
                    return;
                }
                switch (e.key) {
                case Qt.Key_Up: Wallpaper.control = (row + n - 1) % n; return;
                case Qt.Key_Down: Wallpaper.control = (row + 1) % n; return;
                case Qt.Key_Left: case Qt.Key_Right: {
                    const d = e.key === Qt.Key_Left ? -1 : 1;
                    if (row < 4) Wallpaper.nudge(d * fine);
                    else if (row === 4) win.zoomAt(Math.pow(shift ? 1.03 : 1.12, d), win.sw / 2, win.sh / 2);
                    else Wallpaper.tool = (Wallpaper.tool + 4 + d) % 4;
                    return;
                }
                case Qt.Key_Space: if (row === 5) Wallpaper.useTool(); return;
                case Qt.Key_Plus: case Qt.Key_Equal: win.zoomAt(1.12, win.sw / 2, win.sh / 2); return;
                case Qt.Key_Minus: win.zoomAt(1 / 1.12, win.sw / 2, win.sh / 2); return;
                case Qt.Key_0: case Qt.Key_Backspace: Wallpaper.resetControl(); return;
                case Qt.Key_R: Wallpaper.resetAll(); return;
                case Qt.Key_E: Wallpaper.editing = false; return;
                }
            }
            switch (e.key) {
            case Qt.Key_E: Wallpaper.editing = true; break;
            case Qt.Key_BracketLeft: Wallpaper.rotate(-90); break;
            case Qt.Key_BracketRight: Wallpaper.rotate(90); break;
            case Qt.Key_F: Wallpaper.flip(); break;
            case Qt.Key_Left: Wallpaper.step(-1); break;
            case Qt.Key_Right: case Qt.Key_Tab: Wallpaper.step(1); break;
            case Qt.Key_Backtab: Wallpaper.step(-1); break;
            case Qt.Key_Home: Wallpaper.select(0); break;
            case Qt.Key_End: Wallpaper.select(Wallpaper.files.length - 1); break;
            case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: Wallpaper.apply(); break;
            case Qt.Key_Escape: Wallpaper.editing ? Wallpaper.editing = false : Wallpaper.hide(); break;
            default: e.accepted = false;
            }
        }
    }

    // Rule-of-thirds grid while cropping (crop row picked or dragging).
    Item {
        anchors.fill: preview
        visible: Wallpaper.editing && (Wallpaper.control === 4 || cropArea.pressed)
        opacity: 0.45
        Repeater {
            model: 2
            delegate: Rectangle { required property int index; x: (index + 1) * win.sw / 3; width: 1; height: win.sh; color: "white" }
        }
        Repeater {
            model: 2
            delegate: Rectangle { required property int index; y: (index + 1) * win.sh / 3; height: 1; width: win.sw; color: "white" }
        }
    }

    // ---------- the edit card (E) ----------
    Item {
        id: editCard
        readonly property bool on: Wallpaper.editing && win.shown
        width: 340
        height: editBody.implicitHeight + 32
        x: win.sw - width - 28 + (on ? 0 : 40)
        y: Math.max(28, card.y - height - 16)
        opacity: on ? Math.min(1, win.progress * 1.4) * (cropArea.pressed ? 0.15 : 1) : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        ShaderEffectSource {
            id: editBehind
            anchors.fill: parent
            sourceItem: preview
            sourceRect: Qt.rect(editCard.x, editCard.y, editCard.width, editCard.height)
            visible: false
        }
        Rectangle { id: editShape; anchors.fill: parent; radius: 26; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            source: editBehind
            autoPaddingEnabled: false
            blurEnabled: true; blur: 1; blurMax: 64
            saturation: 0.4
            maskEnabled: true; maskSource: editShape
        }
        Glass { anchors.fill: parent; radius: 26; tintOpacity: 0.55; tint: pal.glassTint }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true; onPressed: keys.forceActiveFocus() }

        Column {
            id: editBody
            x: 16; y: 16
            width: editCard.width - 32
            spacing: 10

            Item {
                width: parent.width
                height: 28
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Edit"; font.pixelSize: 15; font.weight: Font.DemiBold }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    IconBtn { icon: "undo"; enabled: Wallpaper.canUndo; tip: "Ctrl+Z"; onActivated: Wallpaper.undo() }
                    IconBtn { icon: "redo"; enabled: Wallpaper.canRedo; tip: "Ctrl+Y"; onActivated: Wallpaper.redo() }
                }
            }

            Repeater {
                model: [["brightness", "light_mode", "Brightness"], ["contrast", "contrast", "Contrast"],
                        ["saturation", "palette", "Saturation"], ["warmth", "thermostat", "Warmth"]]
                delegate: AdjustSlider {
                    required property var modelData
                    required property int index
                    width: editBody.width
                    key: modelData[0]
                    icon: modelData[1]
                    title: modelData[2]
                    active: Wallpaper.control === index
                    onPicked: Wallpaper.control = index
                }
            }

            // Crop: zoom (←/→ when picked); drag the picture to move it.
            Item {
                id: cropRow
                readonly property bool active: Wallpaper.control === 4
                readonly property real zoom: Wallpaper.cropFor(Wallpaper.selected).zoom
                width: editBody.width
                height: 46
                Rectangle {
                    anchors.fill: parent; anchors.margins: -4; radius: 12
                    color: cropRow.active ? Qt.alpha(pal.primary, 0.14) : "transparent"
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
                MaterialIcon { id: cropIcon; y: 2; icon: "crop"; size: 16; color: cropRow.active ? pal.primary : Colors.surfaceVariantText }
                Label { anchors.left: cropIcon.right; anchors.leftMargin: 6; y: 1; text: "Crop"; font.pixelSize: 13 }
                Label {
                    anchors.right: parent.right; y: 1
                    secondary: true
                    font.features: { "tnum": 1 }
                    text: Math.round(cropRow.zoom * 100) + "%"
                }
                Item {
                    id: zoomTrack
                    y: 26
                    width: parent.width; height: 14
                    readonly property real t: (cropRow.zoom - 1) / (Wallpaper.maxZoom - 1)
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Colors.surfaceText, 0.15) }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: zoomTrack.t * parent.width; height: 4; radius: 2; color: pal.primary }
                    Rectangle { width: 14; height: 14; radius: 7; x: zoomTrack.t * zoomTrack.width - 7; color: pal.primary }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        function set(mx) {
                            const t = Math.max(0, Math.min(1, (mx - 6) / zoomTrack.width));
                            const z = 1 + t * (Wallpaper.maxZoom - 1);
                            win.zoomAt(z / cropRow.zoom, win.sw / 2, win.sh / 2);
                        }
                        onPressed: m => { Wallpaper.control = 4; keys.forceActiveFocus(); set(m.x); }
                        onPositionChanged: m => { if (pressed) set(m.x); }
                        onDoubleClicked: Wallpaper.resetCrop()
                    }
                }
            }

            // Rotate / flip / reset: ←/→ pick, Space presses (when this row is picked).
            Item {
                id: toolRow
                readonly property bool active: Wallpaper.control === 5
                width: editBody.width
                height: 42
                Rectangle {
                    anchors.fill: parent; anchors.margins: -4; radius: 12
                    color: toolRow.active ? Qt.alpha(pal.primary, 0.14) : "transparent"
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    IconBtn { icon: "rotate_left"; focused: toolRow.active && Wallpaper.tool === 0; onActivated: { Wallpaper.control = 5; Wallpaper.tool = 0; Wallpaper.useTool(); } }
                    IconBtn { icon: "rotate_right"; focused: toolRow.active && Wallpaper.tool === 1; onActivated: { Wallpaper.control = 5; Wallpaper.tool = 1; Wallpaper.useTool(); } }
                    IconBtn {
                        icon: "flip"
                        on: Wallpaper.adjustFor(Wallpaper.selected).flip
                        focused: toolRow.active && Wallpaper.tool === 2
                        onActivated: { Wallpaper.control = 5; Wallpaper.tool = 2; Wallpaper.useTool(); }
                    }
                    Item { width: 8; height: 1 }
                    StripButton {
                        text: "Reset all"; hint: "R"
                        border.width: toolRow.active && Wallpaper.tool === 3 ? 2 : 0
                        border.color: pal.primary
                        onActivated: { Wallpaper.control = 5; Wallpaper.tool = 3; Wallpaper.useTool(); }
                    }
                }
            }

            Label {
                width: parent.width
                secondary: true
                wrapMode: Text.Wrap
                // Only the keys that do something on the picked row.
                text: (Wallpaper.control < 4 ? "←→ adjust (Shift: fine) · 0 reset"
                     : Wallpaper.control === 4 ? "←→ zoom · drag or Alt+arrows to move · 0 reset"
                     : "←→ choose · Space to press it")
                    + "  ·  ↑↓ other rows · Esc done"
            }

            // The colors, named.
            Label { text: "Shell colors from this"; secondary: true; font.weight: Font.DemiBold; topPadding: 4 }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: [["primary", "Primary"], ["secondary", "Secondary"], ["tertiary", "Tertiary"],
                            ["primaryContainer", "Container"], ["surfaceContainerHigh", "Surface"], ["glassTint", "Glass"]]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property color c: pal.p[modelData[0]] ?? "transparent"
                        width: (editBody.width - 12) / 3
                        height: 30
                        radius: 8
                        color: c
                        border.width: 1
                        border.color: Qt.alpha("#ffffff", 0.12)
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData[1]
                            font.family: Theme.font
                            font.pixelSize: 11
                            color: (parent.c.r * 0.299 + parent.c.g * 0.587 + parent.c.b * 0.114) > 0.55 ? "#1a1a1a" : "#f0f0f0"
                        }
                    }
                }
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
        Glass { anchors.fill: parent; radius: 26; tintOpacity: 0.55; tint: pal.glassTint }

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
                            if (f && f.imageWidth > 0) {
                                const aspectOff = Math.abs(f.imageWidth / f.imageHeight - win.sw / win.sh) > 0.02;
                                if (c.zoom > 1.001) parts.push(`${Math.round(c.zoom * 100)}%`);
                                if (Wallpaper.editing) parts.push("drag to move · scroll to zoom");
                                else parts.push(aspectOff ? "E edit / crop" : "E edit");
                            } else if (!Wallpaper.editing) parts.push("E edit");
                            if (Wallpaper.selected === Wallpaper.current) parts.push("current");
                            return parts.join("  ·  ");
                        }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    // The shell's colors from this picture (live while editing).
                    Swatches { anchors.verticalCenter: parent.verticalCenter }
                    Item { width: 4; height: 1 }
                    StripButton { text: Wallpaper.editing ? "Done" : "Edit"; hint: "E"; onActivated: Wallpaper.editing = !Wallpaper.editing }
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
                        color: pal.surfaceContainerHigh
                        scale: th.sel ? 1 : (hover.containsMouse ? 0.96 : 0.92)
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        Image {
                            id: timg
                            anchors.fill: parent
                            anchors.margins: 3
                            source: Wallpaper.thumbOf(th.modelData) ? "file://" + Wallpaper.thumbOf(th.modelData) : ""
                            sourceSize: Qt.size(win.thumbW * 2, win.thumbW * 2)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            visible: false
                            onStatusChanged: if (status === Image.Ready || status === Image.Error) win.thumbsLoaded++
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
                            border.color: th.sel ? pal.primary : "transparent"
                            Behavior on border.color { ColorAnimation { duration: 180 } }
                        }
                        // The one that's set now.
                        Rectangle {
                            visible: th.modelData === Wallpaper.current
                            anchors { right: parent.right; top: parent.top; margins: 8 }
                            width: 20; height: 20; radius: 10
                            color: pal.primary
                            MaterialIcon { anchors.centerIn: parent; icon: "check"; size: 14; color: pal.primaryText }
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
        readonly property color fg: accent ? pal.primaryText : Colors.surfaceText
        color: accent ? pal.primary : Qt.alpha(Colors.surfaceText, 0.08)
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

    // A -1..1 slider with the zero in the middle (fill grows from there).
    component AdjustSlider: Item {
        id: sl
        property string key
        property string icon
        property string title
        property bool active: false
        signal picked()
        readonly property real value: Wallpaper.adjustFor(Wallpaper.selected)[key] ?? 0
        height: 46
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 12
            color: sl.active ? Qt.alpha(pal.primary, 0.14) : "transparent"
            Behavior on color { ColorAnimation { duration: 140 } }
        }
        MaterialIcon { id: slIcon; y: 2; icon: sl.icon; size: 16; color: sl.active ? pal.primary : Colors.surfaceVariantText }
        Label { anchors.left: slIcon.right; anchors.leftMargin: 6; y: 1; text: sl.title; font.pixelSize: 13 }
        Label {
            anchors.right: parent.right; y: 1
            secondary: true
            font.features: { "tnum": 1 }
            text: (sl.value > 0 ? "+" : "") + Math.round(sl.value * 100)
        }
        Item {
            id: track
            x: 0; y: 26
            width: parent.width; height: 14
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Colors.surfaceText, 0.15) }
            Rectangle {   // fill from the middle
                anchors.verticalCenter: parent.verticalCenter
                x: Math.min(track.width / 2, track.width / 2 * (1 + sl.value))
                width: Math.abs(sl.value) * track.width / 2
                height: 4; radius: 2
                color: pal.primary
            }
            Rectangle { x: track.width / 2 - 1; anchors.verticalCenter: parent.verticalCenter; width: 2; height: 10; radius: 1; color: Qt.alpha(Colors.surfaceText, 0.35) }
            Rectangle {
                width: 14; height: 14; radius: 7
                x: track.width / 2 * (1 + sl.value) - 7
                color: pal.primary
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                function set(mx) { Wallpaper.setControl(sl.key, (mx - 6) / track.width * 2 - 1); }
                onPressed: m => { sl.picked(); keys.forceActiveFocus(); set(m.x); }
                onPositionChanged: m => { if (pressed) set(m.x); }
                onDoubleClicked: Wallpaper.setControl(sl.key, 0)
            }
        }
    }

    component IconBtn: Rectangle {
        id: ib
        property string icon
        property string tip: ""
        property bool on: false
        property bool focused: false     // keyboard-picked in the edit card
        signal activated()
        width: 34; height: 34; radius: 17
        border.width: focused ? 2 : 0
        border.color: pal.primary
        opacity: enabled ? 1 : 0.35
        color: on ? Qt.alpha(pal.primary, 0.25) : ibMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.1) : Qt.alpha(Colors.surfaceText, 0.05)
        MaterialIcon { anchors.centerIn: parent; icon: ib.icon; size: 18; color: ib.on ? pal.primary : Colors.surfaceText }
        MouseArea {
            id: ibMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { keys.forceActiveFocus(); ib.activated(); }
        }
    }

    // Compact palette dots for the strip header.
    component Swatches: Row {
        spacing: 4
        Repeater {
            model: ["primary", "secondary", "tertiary", "primaryContainer", "surfaceContainerHigh"]
            delegate: Rectangle {
                required property string modelData
                width: 16; height: 16; radius: 8
                color: pal.p[modelData] ?? "transparent"
                border.width: 1
                border.color: Qt.alpha("#ffffff", 0.18)
                Behavior on color { ColorAnimation { duration: 200 } }
            }
        }
    }
}
