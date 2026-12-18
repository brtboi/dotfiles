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
    function setCrop(p, c) {
        const e = Object.assign({}, edits);
        e[p] = c;
        edits = e;
    }
    function resetCrop() { if (selected) setCrop(selected, { x: 0.5, y: 0.5, zoom: 1 }); }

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
        const c = cropFor(selected);
        const old = crops[selected] ?? { x: 0.5, y: 0.5, zoom: 1 };
        const unchanged = selected === current && Math.abs(old.x - c.x) < 1e-6
            && Math.abs(old.y - c.y) < 1e-6 && Math.abs(old.zoom - c.zoom) < 1e-6;
        if (unchanged) { hide(); return; }
        try { saveCrops(selected); } catch (e) { console.warn("wallpaper: saving crops: " + e); }
        const cr = Object.assign({}, crops);
        cr[selected] = c;
        crops = cr;
        current = selected;
        const pc = palettes[selected];
        if (pc && Object.keys(pc).length) Colors.preview = pc;   // until colors.json catches up
        applying = true;
        closeWatchdog.restart();
        applier.running = false;
        applier.command = ["python3", script, "apply", selected, String(c.x), String(c.y), String(c.zoom)];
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
        const cmds = Object.keys(edits).filter(p => p !== skip).map(p => {
            const c = edits[p];
            return ["python3", script, "crop", p, String(c.x), String(c.y), String(c.zoom)];
        });
        if (cmds.length === 0) return;
        const q = s => "'" + String(s).replace(/'/g, "'\\''") + "'";
        Quickshell.execDetached(["sh", "-c", cmds.map(c => c.map(q).join(" ")).join(" && ")]);
        crops = Object.assign({}, crops, edits);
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
