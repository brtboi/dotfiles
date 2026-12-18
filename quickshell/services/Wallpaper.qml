pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The wallpaper picker (overlays/WallpaperPicker.qml):
//   qs ipc call wallpaper open | close | toggle
//
// Lists ~/Pictures/Wallpapers, previews the highlighted image full screen
// with its crop (drag / scroll in the picker), and on Enter hands it to
// niri/scripts/wallpaper.py, which renders it per screen and
// recolors everything from it (theme.py). The shell's colors follow the
// highlighted image live while browsing (Colors.preview) and go back on
// cancel.
//
// A crop is {x, y, zoom}: the center of the screen-shaped "cover" window,
// as a fraction of the image, and how far it's zoomed in (>= 1). box()
// is the same math as wallpaper.py's crop_box().
//
// Edits (E in the picker): an adjust {brightness, contrast, saturation,
// warmth (-1..1), rotate (0/90/180/270), flip} per image, previewed by
// shaders/adjust.frag.in and rendered by wallpaper.py the same way. Crop
// and adjust changes go through change(), which keeps an undo/redo history
// per image (Ctrl+Z / Ctrl+Y); quick repeats of the same change (a drag,
// holding an arrow) are one step. livePalette: the colors matugen derives
// from the highlighted image as it's cropped/edited (wallpaper.py palette).
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: home + "/Pictures/Wallpapers"
    readonly property string script: home + "/.config/niri/scripts/wallpaper.py"
    readonly property string themeScript: home + "/.config/niri/scripts/theme.py"
    readonly property real maxZoom: 4

    property bool open: false
    property string output: ""
    property var files: []
    property int index: 0
    readonly property string selected: files[index] ?? ""
    property string current: ""     // the wallpaper that's set
    property var crops: ({})        // saved crops (state file)
    property var edits: ({})        // crops changed since opening
    property var adjusts: ({})      // saved edits (state file)
    property var adjEdits: ({})     // edits changed since opening
    property bool editing: false    // the picker's edit panel is open
    // The edit card's rows (Up/Down): four sliders, crop (zoom), and the
    // rotate/flip/reset buttons (Left/Right pick one: `tool`).
    property int control: 0
    property int tool: 0
    readonly property var controls: ["brightness", "contrast", "saturation", "warmth", "crop", "transform"]
    readonly property var noAdjust: ({ brightness: 0, contrast: 0, saturation: 0, warmth: 0, rotate: 0, flip: false })
    property bool applying: false
    // Made ready when the picker opens, so stepping is instant: the file
    // to show for each image (a ≤4608 px copy of big ones, from
    // `wallpaper.py previews`; the picker keeps them all decoded while
    // open) and each image's colors (`theme.py previews`, cached).
    property var previews: ({})
    property var palettes: ({})
    function previewOf(p) { return previews[p]?.preview ?? p; }
    function thumbOf(p) { return previews[p]?.thumb ?? ""; }   // "" until made (originals are slow)

    function cropFor(p) { return edits[p] ?? crops[p] ?? { x: 0.5, y: 0.5, zoom: 1 }; }
    function adjustFor(p) { return Object.assign({}, noAdjust, adjEdits[p] ?? adjusts[p] ?? {}); }
    function sameCrop(a, b) {
        return Math.abs(a.x - b.x) < 1e-6 && Math.abs(a.y - b.y) < 1e-6 && Math.abs(a.zoom - b.zoom) < 1e-6;
    }
    function sameAdjust(a, b) {
        a = Object.assign({}, noAdjust, a ?? {}); b = Object.assign({}, noAdjust, b ?? {});
        return Object.keys(noAdjust).every(k => typeof a[k] === "number" ? Math.abs(a[k] - b[k]) < 1e-3 : a[k] === b[k]);
    }
    function isPlain(a) { return sameAdjust(a, noAdjust); }

    // ---------- changes + undo/redo ----------
    property var undoStacks: ({})   // path -> [{crop, adj}]
    property var redoStacks: ({})
    property string lastGroup: ""
    property real lastTime: 0
    function snapshot(p) { return { crop: cropFor(p), adj: adjustFor(p) }; }
    function restore(p, st) {
        const e = Object.assign({}, edits); e[p] = st.crop; edits = e;
        const a = Object.assign({}, adjEdits); a[p] = st.adj; adjEdits = a;
    }
    // Set p's crop and/or adjust (null = keep). `group`: repeats of the same
    // group within 0.7 s merge into one undo step.
    function change(p, crop, adj, group) {
        if (!p) return;
        const now = Date.now();
        const merge = !!group && lastGroup === group + "|" + p && now - lastTime < 700;
        if (!merge) {
            const u = Object.assign({}, undoStacks); u[p] = (u[p] ?? []).concat([snapshot(p)]).slice(-100); undoStacks = u;
            const rs = Object.assign({}, redoStacks); rs[p] = []; redoStacks = rs;
        }
        lastGroup = group ? group + "|" + p : "";
        lastTime = now;
        restore(p, { crop: crop ?? cropFor(p), adj: adj ?? adjustFor(p) });
    }
    function undo() {
        const p = selected, u = undoStacks[p] ?? [];
        if (!u.length) return;
        const rs = Object.assign({}, redoStacks); rs[p] = (rs[p] ?? []).concat([snapshot(p)]); redoStacks = rs;
        const st = u[u.length - 1];
        const uu = Object.assign({}, undoStacks); uu[p] = u.slice(0, -1); undoStacks = uu;
        lastGroup = "";
        restore(p, st);
    }
    function redo() {
        const p = selected, rd = redoStacks[p] ?? [];
        if (!rd.length) return;
        const u = Object.assign({}, undoStacks); u[p] = (u[p] ?? []).concat([snapshot(p)]); undoStacks = u;
        const st = rd[rd.length - 1];
        const rs = Object.assign({}, redoStacks); rs[p] = rd.slice(0, -1); redoStacks = rs;
        lastGroup = "";
        restore(p, st);
    }
    readonly property bool canUndo: (undoStacks[selected]?.length ?? 0) > 0
    readonly property bool canRedo: (redoStacks[selected]?.length ?? 0) > 0

    function setCrop(p, c) { change(p, c, null, "crop"); }
    function resetCrop() { if (selected) change(selected, { x: 0.5, y: 0.5, zoom: 1 }, null, ""); }
    // Edit panel actions (keys in the picker).
    function nudge(d) {
        if (control > 3) return;
        const a = adjustFor(selected), k = controls[control];
        a[k] = Math.round(Math.max(-1, Math.min(1, a[k] + d)) * 100) / 100;
        change(selected, null, a, "adj:" + k);
    }
    function setControl(k, v) {
        const a = adjustFor(selected);
        a[k] = Math.round(Math.max(-1, Math.min(1, v)) * 100) / 100;
        change(selected, null, a, "adj:" + k);
    }
    function resetControl() {
        if (control < 4) setControl(controls[control], 0);
        else if (control === 4) resetCrop();
    }
    function useTool() {
        if (tool === 0) rotate(-90);
        else if (tool === 1) rotate(90);
        else if (tool === 2) flip();
        else resetAll();
    }
    // Rotating/flipping changes what the crop is relative to: re-center it.
    function rotate(d) {
        const a = adjustFor(selected);
        a.rotate = ((a.rotate + d) % 360 + 360) % 360;
        change(selected, { x: 0.5, y: 0.5, zoom: cropFor(selected).zoom }, a, "");
    }
    function flip() {
        const a = adjustFor(selected), c = cropFor(selected);
        a.flip = !a.flip;
        change(selected, { x: 1 - c.x, y: c.y, zoom: c.zoom }, a, "");
    }
    function resetAll() { if (selected) change(selected, { x: 0.5, y: 0.5, zoom: 1 }, noAdjust, ""); }

    // ---------- live colors ----------
    property var livePalette: ({})
    property string liveKey: ""
    property string livePath: ""    // whose livePalette it is (kept while the next one computes)
    function lookKey(p) { return p + JSON.stringify(cropFor(p)) + JSON.stringify(adjustFor(p)); }
    // What the highlighted image would color the shell: live when it's been
    // edited/cropped (and computed), else the cached full-image palette.
    readonly property var shownPalette: {
        const p = selected;
        const plain = isPlain(adjustFor(p)) && sameCrop(cropFor(p), { x: 0.5, y: 0.5, zoom: 1 });
        // While a new one computes, keep the last colors for this image (not
        // the unedited ones, which flashed back after every change).
        if (!plain && livePath === p && Object.keys(livePalette).length) return livePalette;
        return palettes[p] ?? ({});
    }
    readonly property string selectedLook: open && selected ? lookKey(selected) : ""
    onSelectedLookChanged: if (selectedLook) livePaletteTimer.restart()
    Timer {
        id: livePaletteTimer
        interval: 200
        onTriggered: {
            const p = root.selected;
            if (!root.open || !p) return;
            const c = root.cropFor(p), a = root.adjustFor(p);
            if (root.isPlain(a) && root.sameCrop(c, { x: 0.5, y: 0.5, zoom: 1 })) return;
            const key = root.lookKey(p);
            if (key === root.liveKey) return;
            livePaletter.key = key;
            livePaletter.path = p;
            livePaletter.running = false;
            livePaletter.command = ["python3", root.script, "palette", root.thumbOf(p) || root.previewOf(p),
                                    String(c.x), String(c.y), String(c.zoom), JSON.stringify(a)];
            livePaletter.running = true;
        }
    }
    Process {
        id: livePaletter
        property string key
        property string path
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.livePalette = JSON.parse(text);
                    root.liveKey = livePaletter.key;
                    root.livePath = livePaletter.path;
                } catch (e) {}
                if (root.selectedLook && root.selectedLook !== root.liveKey) livePaletteTimer.restart();
            }
        }
    }

    // The image rectangle {x, y, w, h} (image px) an sw x sh screen shows.
    function box(iw, ih, sw, sh, c) {
        if (iw <= 0 || ih <= 0 || sw <= 0 || sh <= 0) return { x: 0, y: 0, w: Math.max(1, iw), h: Math.max(1, ih) };
        const a = sw / sh;
        let bw = iw, bh = iw / a;
        if (iw / ih > a) { bw = ih * a; bh = ih; }
        const z = Math.max(1, c.zoom);
        const w = bw / z, h = bh / z;
        const cx = Math.min(Math.max(c.x * iw, w / 2), iw - w / 2);
        const cy = Math.min(Math.max(c.y * ih, h / 2), ih - h / 2);
        return { x: cx - w / 2, y: cy - h / 2, w, h };
    }
    // A crop whose center is inside the allowed range (so drags don't
    // "store up" movement past the edge).
    function clamped(iw, ih, sw, sh, c) {
        const b = box(iw, ih, sw, sh, c);
        return { x: (b.x + b.w / 2) / iw, y: (b.y + b.h / 2) / ih, zoom: Math.min(maxZoom, Math.max(1, c.zoom)) };
    }

    function show() {
        if (open) { hide(); return; }
        Ui.quiet(400);
        Ui.closeCc();
        Ui.popout = "";
        Launcher.hide();
        Picker.hide();
        edits = ({});
        adjEdits = ({});
        undoStacks = ({});
        redoStacks = ({});
        editing = false;
        control = 0;
        output = Ui.focusedOutput();
        // Files, copies and thumbnails were prepared at startup: open now,
        // re-check the folder in the background.
        if (files.length) {
            index = Math.max(0, files.indexOf(current));
            open = true;
        } else openWhenListed = true;
        refresh();
    }
    property bool openWhenListed: false
    function refresh() { lister.running = true; }
    Component.onCompleted: refresh()
    // Closing must never fail: close first, then the bookkeeping.
    function hide() {
        if (!open) return;
        open = false;
        editing = false;
        Colors.preview = ({});
        try { saveCrops(""); } catch (e) { console.warn("wallpaper: saving crops: " + e); }
    }
    function step(d) {
        if (files.length === 0) return;
        index = (index + d + files.length) % files.length;
    }
    function select(i) { if (i >= 0 && i < files.length) index = i; }

    // Enter: remember every crop and set the highlighted image. The
    // background layer (overlays/WallpaperLayer.qml) switches at once; the
    // picker fades away as soon as the background under it has drawn the
    // new image (shown()), revealing the identical picture. The script
    // then renders per-screen copies and recolors the apps in the
    // background; the shell keeps the previewed colors until it's done.
    function apply() {
        if (!selected) return;
        const c = cropFor(selected), a = adjustFor(selected);
        const old = crops[selected] ?? { x: 0.5, y: 0.5, zoom: 1 };
        const unchanged = selected === current && sameCrop(old, c) && sameAdjust(adjusts[selected], a);
        if (unchanged) { hide(); return; }
        try { saveCrops(selected); } catch (e) { console.warn("wallpaper: saving crops: " + e); }
        const cr = Object.assign({}, crops);
        cr[selected] = c;
        crops = cr;
        const ad = Object.assign({}, adjusts);
        ad[selected] = a;
        adjusts = ad;
        current = selected;
        editing = false;
        const pc = shownPalette;
        if (pc && Object.keys(pc).length) Colors.preview = pc;   // until colors.json catches up
        applying = true;
        closeWatchdog.restart();
        applier.running = false;
        applier.command = ["python3", script, "apply", selected, String(c.x), String(c.y), String(c.zoom), JSON.stringify(a)];
        applier.running = true;
    }
    // The background on `screenName` has drawn the current wallpaper.
    function shown(screenName) {
        if (applying && open && screenName === output) { open = false; closeWatchdog.stop(); }
    }
    // Never leave the picker up if that signal doesn't come.
    Timer {
        id: closeWatchdog
        interval: 3000
        onTriggered: root.open = false
    }

    // Persist edited crops (except `skip`, which apply passes on itself).
    function saveCrops(skip) {
        const paths = Object.keys(Object.assign({}, edits, adjEdits)).filter(p => p !== skip);
        const cmds = paths.map(p => {
            const c = cropFor(p);
            return ["python3", script, "crop", p, String(c.x), String(c.y), String(c.zoom), JSON.stringify(adjustFor(p))];
        });
        if (cmds.length === 0) return;
        const q = s => "'" + String(s).replace(/'/g, "'\\''") + "'";
        Quickshell.execDetached(["sh", "-c", cmds.map(c => c.map(q).join(" ")).join(" && ")]);
        crops = Object.assign({}, crops, edits);
        adjusts = Object.assign({}, adjusts, adjEdits);
    }

    // Live shell colors for the highlighted image while browsing.
    // While browsing only the picker's strip previews the colors (see
    // WallpaperPicker's `pal`); the shell is recolored once, on apply.
    Process {
        id: lister
        command: ["find", root.dir, "-maxdepth", "1", "-type", "f", "(", "-iname", "*.jpg", "-o",
                  "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp", ")"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").filter(l => l).sort((a, b) => a.localeCompare(b));
                // Only when it changed: a new array rebuilds the picker's layers.
                if (list.join("\n") !== root.files.join("\n")) {
                    const sel = root.selected;
                    root.files = list;
                    root.index = Math.max(0, list.indexOf(root.open ? sel : root.current));
                }
                if (root.openWhenListed) {
                    root.openWhenListed = false;
                    root.index = Math.max(0, root.files.indexOf(root.current));
                    root.open = true;
                }
                if (root.files.length) {
                    previewMaker.command = ["python3", root.script, "previews"].concat(root.files);
                    previewMaker.running = true;
                    paletteMaker.command = ["python3", root.themeScript, "previews"].concat(root.files);
                    paletteMaker.running = true;
                }
            }
        }
    }

    Process {
        id: previewMaker
        stdout: StdioCollector {
            onStreamFinished: { try { root.previews = JSON.parse(text); } catch (e) {} }
        }
    }
    Process {
        id: paletteMaker
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.palettes = JSON.parse(text); } catch (e) {}
            }
        }
    }

    Process {
        id: applier
        onExited: {
            root.applying = false;
            Colors.preview = ({});   // colors.json has the same colors now
        }
    }

    // Saved state (wallpaper.py writes it): the current image, crops, and
    // the per-screen renders {output: {file, src, crop}}.
    property var renders: ({})
    FileView {
        id: stateFile
        path: root.home + "/.local/state/wallpaper.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (!root.applying) root.current = s.current ?? "";
                root.crops = Object.assign({}, s.crops ?? {}, root.applying ? root.crops : {});
                root.adjusts = Object.assign({}, s.adjust ?? {}, root.applying ? root.adjusts : {});
                root.renders = s.renders ?? {};
            } catch (e) {}
        }
    }

    Connections {
        target: Niri
        function onUserAction() { if (Date.now() >= Ui.quietUntil) root.hide(); }
    }

    IpcHandler {
        target: "wallpaper"
        function open(): void { if (!root.open) root.show(); }
        function close(): void { root.hide(); }
        function toggle(): void { root.show(); }
        function next(): void { root.step(1); }
        function prev(): void { root.step(-1); }
    }
}
