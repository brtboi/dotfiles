pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The snipping tool (Print, Mod+Shift+S, or "snip" in the launcher):
//   qs ipc call snip open | toggle | close
//   qs ipc call snip screen   (the whole focused screen, no overlay)
//   qs ipc call snip window   (the focused window, no overlay)
//   qs ipc call snip settings (open with the settings showing)
//
// Opening freezes every screen (overlays/Snipper.qml). Drag a box and it's
// captured on release; Space takes the whole screen under the pointer, W
// the focused window.
// Either way the PNG goes to the clipboard and, if `save` is on, into
// `folder`. Tab opens the settings below.
Singleton {
    id: root

    property bool open: false
    property string output: ""        // the screen with the card + keyboard
    property string hoverOutput: ""   // screen under the pointer (Space)
    property bool settingsOpen: false
    // Bumped on every open; each screen snapshots itself when it changes.
    property int session: 0

    readonly property string home: Quickshell.env("HOME")
    readonly property string defaultFolder: home + "/Downloads/Screenshots"
    readonly property string folder: settings.folder || defaultFolder
    function tildify(p) { return p.startsWith(home) ? "~" + p.slice(home.length) : p; }
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // grim saves exact pixels; without it we fall back to Qt (see Snipper).
    property bool hasGrim: false
    Process {
        running: true
        command: ["sh", "-c", "command -v grim"]
        onExited: code => root.hasGrim = code === 0
    }

    // Settings (kept in the shell's state dir).
    readonly property bool save: settings.save
    readonly property bool notify: settings.notify
    readonly property bool cursor: settings.cursor
    function set(key, value) { settings[key] = value; settingsFile.writeAdapter(); }

    // delayMs: let something close first (launcher, control center) so it
    // isn't in the snapshot.
    function show(delayMs) {
        if (open) return;
        Ui.closeCc();
        Ui.popout = "";
        Launcher.hide();
        if (delayMs > 0) { delay.interval = delayMs; delay.restart(); return; }
        settingsOpen = false;
        instant = false;
        output = Ui.focusedOutput();
        hoverOutput = output;
        session++;
        open = true;
    }
    // Space: the named screen captures all of itself.
    signal fullScreenRequested(string output)
    // Whole focused screen straight away, no overlay (Ctrl+Print).
    property bool instant: false
    function screen() { show(0); instant = true; }
    function hide() { open = false; settingsOpen = false; }
    Timer { id: delay; onTriggered: root.show(0) }

    // W: the focused window, rendered by niri on its own (nothing on top of
    // it, nothing cut off). The overlay never takes niri's window focus, so
    // "focused" is still the window you were in.
    function window() {
        hide();
        finish(`${runDir}/snip-window.png`, null,
               `rm -f "$src"
                niri msg action screenshot-window -p ${cursor} --path "$src" || exit 1
                i=0; while [ ! -s "$src" ] && [ $i -lt 60 ]; do sleep 0.05; i=$((i+1)); done`);
    }

    // Pick the save folder (KDE's folder dialog). The overlay steps aside
    // while it's up, then comes back with the settings open.
    function chooseFolder() {
        hide();
        picker.running = true;
    }
    Process {
        id: picker
        command: ["kdialog", "--title", "Save screenshots to", "--getexistingdirectory", root.folder]
        stdout: StdioCollector { id: picked }
        onExited: code => {
            const dir = picked.text.trim();
            if (code === 0 && dir) root.set("folder", dir === root.defaultFolder ? "" : dir);
            root.show(0);
            root.settingsOpen = true;
        }
    }

    // A snipper surface hands us the full-screen grab plus the box to keep
    // (physical px; null = everything). Crop, copy, save, notify. `pre`:
    // shell run first to produce $src.
    function finish(src, rect, pre) {
        const stamp = new Date();
        const pad = n => String(n).padStart(2, "0");
        const name = `Screenshot ${stamp.getFullYear()}-${pad(stamp.getMonth() + 1)}-${pad(stamp.getDate())} `
                   + `${pad(stamp.getHours())}-${pad(stamp.getMinutes())}-${pad(stamp.getSeconds())}.png`;
        const out = save ? `${folder}/${name}` : `${runDir}/snip.png`;
        const crop = rect ? `${rect.width}x${rect.height}+${rect.x}+${rect.y}` : "";
        Quickshell.execDetached(["sh", "-c", `
            src="$1"; out="$2"; crop="$3"; notify="$4"
            ${pre ?? ""}
            mkdir -p "$(dirname "$out")"
            if [ -n "$crop" ]; then magick "$src" -crop "$crop" +repage "$out"
            else magick "$src" "$out"; fi || exit 1
            rm -f "$src"
            wl-copy --type image/png < "$out"
            [ "$notify" = 1 ] || exit 0
            body="Copied to clipboard"
            case "$out" in "$HOME"/*) body="$body · saved to ~\${out#"$HOME"}";; esac
            act=$(notify-send -a Snip -i "$out" -A default=Open --wait "Screenshot" "$body")
            [ "$act" = default ] && exec xdg-open "$out"
        `, "sh", src, out, crop, notify ? "1" : "0"]);
    }

    function openFolder() {
        hide();
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && exec niri msg action spawn -- dolphin "$1"', "sh", folder]);
    }

    IpcHandler {
        target: "snip"
        function open(): void { root.show(0); }
        function toggle(): void { root.open ? root.hide() : root.show(0); }
        function close(): void { root.hide(); }
        function screen(): void { root.screen(); }
        function window(): void { root.window(); }
        function settings(): void { root.show(0); root.settingsOpen = true; }
    }

    FileView {
        id: settingsFile
        path: Quickshell.statePath("snip.json")
        printErrors: false
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: settings
            property bool save: true
            property bool notify: true
            property bool cursor: false
            property string folder: ""     // "" = ~/Downloads/Screenshots
        }
    }
}
