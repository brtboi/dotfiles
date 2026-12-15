pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "symbols.js" as Symbols
import "shortcodes.js" as Shortcodes

// The emoji / symbols / clipboard picker (overlays/Picker.qml), like
// Windows' Win+. and Win+V panel:
//   qs ipc call picker emoji | symbols | clipboard | close
//
// Picking something closes the panel and puts it into the window you were
// in: emoji and symbols are typed (wtype, a virtual keyboard), clipboard
// entries are copied and pasted (Ctrl+V, Ctrl+Shift+V in terminals).
// Without wtype they're only copied. Esc or a click outside closes it.
Singleton {
    id: root

    property bool open: false
    property string output: ""
    property string tab: "emoji"        // clip | emoji | symbols
    // Tab order (Left / Right and Tab walk it): [id, icon, name].
    readonly property var tabs: [["clip", "content_paste", "Clipboard"], ["emoji", "mood", "Emoji"], ["symbols", "function", "Math & symbols"]]
    // Where you last dragged the panel (NaN = centered); kept until the shell restarts.
    property real posX: NaN
    property real posY: NaN

    function setTab(t) {
        tab = t;
        if (t === "clip") loadClips();
    }
    function cycle(step) {
        const ids = tabs.map(x => x[0]);
        setTab(ids[(ids.indexOf(tab) + step + ids.length) % ids.length]);
    }

    function show(t) {
        if (open && tab === t) { hide(); return; }   // same shortcut again
        Ui.quiet(400);
        Ui.closeCc();
        Ui.popout = "";
        Launcher.hide();
        tab = t;
        output = Ui.focusedOutput();
        open = true;
        if (t === "clip") loadClips();
    }
    function hide() { open = false; }

    IpcHandler {
        target: "picker"
        function emoji(): void { root.show("emoji"); }
        function symbols(): void { root.show("symbols"); }
        function clipboard(): void { root.show("clip"); }
        function close(): void { root.hide(); }
    }

    // ---------- putting it into the previous window ----------
    // After we close, focus goes back to that window; then wtype acts there.
    function type(text) {
        hide();
        bump(text);
        Quickshell.execDetached(["sh", "-c",
            'sleep 0.2; command -v wtype >/dev/null && exec wtype -- "$1" || printf %s "$1" | wl-copy', "sh", text]);
    }
    function copy(text) {
        hide();
        bump(text);
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", text]);
    }
    function pasteClip(id) {
        hide();
        Quickshell.execDetached(["sh", "-c", `
            printf '%s\\t\\n' "$1" | cliphist decode | wl-copy
            sleep 0.2
            command -v wtype >/dev/null || exit 0
            app=$(niri msg -j focused-window 2>/dev/null | sed -n 's/.*"app_id":"\\([^"]*\\)".*/\\1/p')
            case "$app" in
                kitty|foot|Alacritty|*terminal*|*Terminal*|org.wezfurlong.wezterm|com.mitchellh.ghostty)
                    wtype -M ctrl -M shift -k v -m shift -m ctrl ;;
                *) wtype -M ctrl -k v -m ctrl ;;
            esac`, "sh", id]);
    }

    // ---------- clipboard history (cliphist) ----------
    // niri starts `wl-paste --watch cliphist store` at login.
    property var clips: []              // [{ id, text, image, size }]
    property bool hasCliphist: true
    readonly property string thumbDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/cliphist-thumbs"
    function loadClips() { clipList.running = false; clipList.running = true; }
    Process {
        id: clipList
        // The list, plus a thumbnail for each image (first 40).
        command: ["sh", "-c", `
            command -v cliphist >/dev/null || { echo NOCLIPHIST; exit 0; }
            mkdir -p "$1"
            cliphist list | head -n 300 > "$1/list"
            grep -P '^\\d+\\t\\[\\[ binary data' "$1/list" | head -n 40 | while IFS="$(printf '\\t')" read -r id rest; do
                [ -s "$1/$id.png" ] || printf '%s\\t\\n' "$id" | cliphist decode > "$1/$id.png" 2>/dev/null
            done
            cat "$1/list"`, "sh", root.thumbDir]
        stdout: StdioCollector {
            onStreamFinished: {
                root.hasCliphist = !text.startsWith("NOCLIPHIST");
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0) continue;
                    const id = line.slice(0, tab), body = line.slice(tab + 1);
                    const img = /^\[\[ binary data .*?(png|jpe?g|webp|gif|bmp)/i.exec(body);
                    out.push({ id, text: img ? "" : body, image: img ? `${root.thumbDir}/${id}.png` : "",
                               size: img ? (/(\d+x\d+)/.exec(body)?.[1] ?? "") : "" });
                }
                root.clips = out;
            }
        }
    }
    function deleteClip(id) {
        clips = clips.filter(c => c.id !== id);
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete; rm -f "$2/$1.png"', "sh", id, thumbDir]);
    }
    function clearClips() {
        clips = [];
        Quickshell.execDetached(["sh", "-c", 'cliphist wipe; rm -rf "$1"', "sh", thumbDir]);
    }

    // ---------- emoji (unicode-emoji's emoji-test.txt) ----------
    // Groups as Windows shows them (Component = skin tone parts, skipped).
    readonly property var groups: [
        { id: "Smileys & Emotion", icon: "sentiment_satisfied", rep: "😀" },
        { id: "People & Body",     icon: "waving_hand",         rep: "👋" },
        { id: "Animals & Nature",  icon: "pets",                rep: "🐶" },
        { id: "Food & Drink",      icon: "restaurant",          rep: "🍔" },
        { id: "Travel & Places",   icon: "directions_car",      rep: "🚗" },
        { id: "Activities",        icon: "sports_soccer",       rep: "⚽" },
        { id: "Objects",           icon: "lightbulb",           rep: "💡" },
        { id: "Symbols",           icon: "favorite",            rep: "❤️" },
        { id: "Flags",             icon: "flag",                rep: "🏁" },
    ]
    property var emojis: []             // [{ char, name, group, codes }]  codes = :shortcodes: (gemoji)
    property bool hasEmojiData: false
    FileView {
        path: "/usr/share/unicode/emoji/emoji-test.txt"
        printErrors: false
        onLoaded: {
            const out = [];
            let group = "";
            for (const line of text().split("\n")) {
                if (line.startsWith("# group:")) { group = line.slice(9).trim(); continue; }
                if (group === "Component") continue;
                const m = /; fully-qualified\s+# (\S+) E[\d.]+ (.+)$/.exec(line);
                if (!m || /skin tone/.test(m[2])) continue;
                const codes = Shortcodes.codes[m[1].replace(/\uFE0F/g, "")] ?? [];
                // Shown name: the :shortcode: as words ("face_with_tears" → "Face with tears"),
                // skipping ones like "+1"; the Unicode name when there's none.
                const code = codes.find(c => /^[a-z]/.test(c));
                const name = code ? code.replace(/_/g, " ") : m[2];
                out.push({ char: m[1], name: name.charAt(0).toUpperCase() + name.slice(1), uname: m[2], group, codes });
            }
            root.emojis = out;
            root.hasEmojiData = out.length > 0;
        }
    }

    // ---------- symbols ----------
    // Named sets (Unicode names), generated into symbols.js.
    readonly property var symbolSets: Symbols.sets
    readonly property var symbolIcons: ({
        "Math": "calculate", "Logic & sets": "join_inner", "Number sets": "tag",
        "Super & subscripts": "superscript", "Fractions": "percent", "Greek": "special_character",
        "Arrows": "arrow_right_alt", "Currency": "attach_money", "Punctuation": "format_quote",
        "Shapes": "category", "Accents": "translate"
    })

    // ---------- recently used (emoji + symbols) ----------
    function bump(ch) {
        const r = [ch].concat(recent.list.filter(x => x !== ch)).slice(0, 32);
        recent.list = r;
        recentFile.writeAdapter();
    }
    readonly property var recentList: recent.list
    FileView {
        id: recentFile
        path: Quickshell.statePath("picker.json")
        printErrors: false
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: recent
            property var list: []
        }
    }
}
