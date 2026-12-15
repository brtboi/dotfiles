pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The launcher (tap Super): search apps, files and the web.
//   qs ipc call launcher toggle | open | close
//   qs ipc call launcher search "<text>"   (open with text, prefixes work: "/notes")
//
// Modes, picked by the first character typed:
//   (none)  apps, ranked by match quality and how often you launch them
//   /       files and folders in ~ (fd: skips hidden and git-ignored files)
//   ?       the web: opens a new Firefox window (a URL goes straight there)
//   :       emoji (Super+.): Enter types it into the window you were in
//   (none)  clipboard history (Super+V, cliphist): Enter pastes it there
//
//   qs ipc call launcher clipboard | emoji   (open in that mode)
//
// Typing into the previous window uses wtype (a virtual keyboard), after
// the launcher has closed and focus has gone back. Shift+Enter only copies.
Singleton {
    id: root

    property bool open: false
    property string output: ""
    property string mode: "apps"          // apps | files | web
    property string query: ""

    readonly property var prefixes: ({ "/": "files", "?": "web", ":": "emoji" })
    readonly property string searchUrl: "https://www.google.com/search?q="

    function showMode(m) { show(); mode = m; }
    function show() {
        Ui.quiet(400);
        Ui.closeCc();
        Ui.popout = "";
        mode = "apps";
        query = "";
        output = Ui.focusedOutput();
        open = true;
    }
    function hide() { open = false; }
    // Asks the panel to put text in the search field.
    signal searchRequested(string text)
    // Tapping Super while the shortcut viewer is up does nothing (you were
    // only showing the Super layer).
    function toggle() {
        if (Shortcuts.open) return;
        open ? hide() : show();
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        function clipboard(): void { root.open && root.mode === "clip" ? root.hide() : root.showMode("clip"); }
        function emoji(): void { root.open && root.mode === "emoji" ? root.hide() : root.showMode("emoji"); }
        function search(text: string): void { if (!root.open) root.show(); root.searchRequested(text); }
    }

    // ---------- results ----------
    // Each result: { kind, title, subtitle, icon (theme icon) | glyph
    // (Material Symbol), run() }.
    readonly property var results: mode === "apps" ? appResults
                                 : mode === "clip" ? clipResults
                                 : mode === "emoji" ? emojiResults
                                 : mode === "files" ? fileResults
                                 : webResults

    // ---- apps ----
    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)

    function score(text, q) {
        if (!text) return 0;
        const t = text.toLowerCase();
        if (t === q) return 100;
        if (t.startsWith(q)) return 90;
        const i = t.indexOf(q);
        if (i > 0 && /[\s\-_.]/.test(t[i - 1])) return 75;
        if (i > 0) return 55;
        // Letters in order ("ffx" → "Firefox"), weaker the more spread out.
        let j = 0, gaps = 0, last = -1;
        for (let k = 0; k < t.length && j < q.length; k++) {
            if (t[k] === q[j]) { if (last >= 0) gaps += k - last - 1; last = k; j++; }
        }
        return j === q.length ? Math.max(5, 30 - gaps * 2) : 0;
    }

    function appResult(a) {
        return {
            kind: "app", title: a.name,
            subtitle: a.genericName || a.comment || "",
            icon: a.icon, glyph: "apps",
            run: () => { root.launchApp(a); root.used(a.id); }
        };
    }

    // Through niri, so each app gets its own scope (see Ui.launch).
    function launchApp(a) {
        let cmd = Array.from(a.command ?? []);
        if (!cmd.length) { a.execute(); return; }
        // Terminal apps (htop, ...) open in kitty, in the app's folder if
        // it names one.
        if (a.runInTerminal)
            cmd = ["kitty"].concat(a.workingDirectory ? ["--directory", a.workingDirectory] : [], ["-e"], cmd);
        else if (a.workingDirectory)
            cmd = ["sh", "-c", 'cd "$1" && shift && exec "$@"', "sh", a.workingDirectory].concat(cmd);
        Ui.launch(cmd);
    }

    // Extra names to find apps by (desktop-entry id → words), for apps
    // whose real name isn't what you'd type.
    readonly property var aliases: ({
        "com.heroicgameslauncher.hgl": ["epic", "epic games", "gog"],
        "yazi": ["files", "file", "explorer", "file explorer", "file manager"],
        "kitty": ["terminal", "console"],
    })

    // Shell tools found by name like apps.
    readonly property var tools: [
        { title: "Snip", subtitle: "Screenshot a selection or the whole screen", glyph: "screenshot_region",
          words: ["snip", "snipping tool", "screenshot", "screen shot", "print screen", "capture"],
          run: () => Snip.show(350) },
    ]
    function toolHits(q) {
        return tools.map(t => ({ t, s: t.words.reduce((m, w) => Math.max(m, score(w, q)), 0) }))
                    .filter(x => x.s >= 55);
    }

    readonly property var appResults: {
        const q = query.trim().toLowerCase();
        const counts = usage.counts;
        if (q === "") {
            // Nothing typed: your 6 most used apps, then every other app
            // A-Z (the list scrolls).
            const top = apps.filter(a => counts[a.id])
                            .sort((x, y) => counts[y.id] - counts[x.id])
                            .slice(0, 6);
            const rest = apps.filter(a => !top.includes(a))
                             .sort((x, y) => (x.name ?? "").localeCompare(y.name ?? ""));
            return top.concat(rest).map(appResult);
        }
        const scored = [];
        for (const a of apps) {
            const s = Math.max(score(a.name, q),
                               score(a.genericName, q) * 0.6,
                               (a.keywords ?? []).reduce((m, k) => Math.max(m, score(k, q) * 0.5), 0),
                               // An alias typed exactly wins outright ("file" → yazi, not Filelight).
                               (aliases[a.id] ?? []).reduce((m, k) => Math.max(m, score(k, q) === 100 ? 120 : score(k, q) * 0.9), 0),
                               score(a.id, q) * 0.4);
            if (s > 0) scored.push({ r: appResult(a), s: s + Math.min(20, Math.log2(1 + (counts[a.id] ?? 0)) * 4) });
        }
        for (const x of toolHits(q))
            scored.push({ r: { kind: "action", title: x.t.title, subtitle: x.t.subtitle, glyph: x.t.glyph, run: x.t.run }, s: x.s + 10 });
        scored.sort((x, y) => y.s - x.s);
        const out = scored.slice(0, 30).map(x => x.r);
        // Nothing matched: offer the other modes.
        if (out.length === 0) {
            out.push({ kind: "action", title: `Search files for “${query.trim()}”`, subtitle: "/  Files and folders",
                       glyph: "folder_open", run: () => { root.mode = "files"; return false; } });
            out.push(webResult(query.trim()));
        }
        return out;
    }

    // ---- web ----
    function webResult(text) {
        const looksUrl = /^(https?:\/\/)?[\w-]+(\.[\w-]+)+(:\d+)?(\/\S*)?$/i.test(text) && !/\s/.test(text);
        const url = looksUrl ? (/^https?:\/\//i.test(text) ? text : "https://" + text)
                             : root.searchUrl + encodeURIComponent(text);
        return {
            kind: "web",
            title: looksUrl ? `Open ${text}` : `Search the web for “${text}”`,
            subtitle: "New Firefox window",
            glyph: looksUrl ? "link" : "travel_explore",
            run: () => Ui.launch(["firefox", "--new-window", url])
        };
    }
    readonly property var webResults: query.trim() === "" ? [] : [webResult(query.trim())]

    // ---- files ----
    property var fileResults: []
    readonly property string home: Quickshell.env("HOME")

    function tildify(p) { return p.startsWith(home) ? "~" + p.slice(home.length) : p; }

    function fileGlyph(name, dir) {
        if (dir) return "folder";
        const ext = (name.match(/\.([^.]+)$/)?.[1] ?? "").toLowerCase();
        const kinds = [
            ["image", "png jpg jpeg gif webp svg bmp heic avif tiff"],
            ["movie", "mp4 mkv webm mov avi m4v"],
            ["music_note", "mp3 flac wav ogg m4a opus aac"],
            ["picture_as_pdf", "pdf"],
            ["code", "c h cpp hpp py js ts tsx jsx qml rs go java kt sh zsh lua rb css scss html json yaml yml toml kdl xml"],
            ["table", "csv xlsx xls ods tsv"],
            ["slideshow", "pptx ppt odp key"],
            ["article", "doc docx odt rtf md txt tex"],
            ["folder_zip", "zip tar gz xz zst bz2 7z rar"],
        ];
        for (const [g, exts] of kinds) if (exts.split(" ").includes(ext)) return g;
        return "draft";
    }

    function fileResult(path) {
        const dir = path.endsWith("/");
        const p = dir ? path.slice(0, -1) : path;
        const name = p.slice(p.lastIndexOf("/") + 1);
        const parent = p.slice(0, p.lastIndexOf("/"));
        return {
            kind: "file", title: name, subtitle: tildify(parent) || "/",
            glyph: fileGlyph(name, dir), path: p, dir,
            run: () => Ui.launch(["xdg-open", p]),
            reveal: () => Ui.launch(["dolphin", "--select", p])
        };
    }

    // Debounced fd run on the longest word; the other words filter the
    // full path. Ranked: name starts with the query, then word starts,
    // folders slightly ahead, shallower paths first.
    readonly property string fileQuery: mode === "files" && open ? query.trim() : ""
    onFileQueryChanged: { fileTimer.restart(); if (fileQuery === "") fileResults = []; }
    Timer {
        id: fileTimer
        interval: 90
        onTriggered: {
            if (root.fileQuery === "") return;
            const words = root.fileQuery.toLowerCase().split(/\s+/);
            const key = words.reduce((a, b) => b.length > a.length ? b : a, "");
            fd.words = words;
            fd.running = false;
            fd.command = ["fd", "-i", "-F", "--color", "never", "--max-results", "400", key, root.home];
            fd.running = true;
        }
    }
    Process {
        id: fd
        property var words: []
        stdout: StdioCollector {
            onStreamFinished: {
                const words = fd.words;
                const q = words.join(" ");
                const rows = [];
                for (const line of text.split("\n")) {
                    if (!line) continue;
                    const lower = line.toLowerCase();
                    if (!words.every(w => lower.includes(w))) continue;
                    const r = root.fileResult(line);
                    const n = r.title.toLowerCase();
                    let s = n === q ? 100 : n.startsWith(q) ? 80
                          : (" ._-".includes(n[n.indexOf(words[0]) - 1] ?? " ") && n.includes(words[0])) ? 60 : 30;
                    if (r.dir) s += 6;
                    s -= r.path.split("/").length;
                    rows.push({ r, s });
                }
                rows.sort((a, b) => b.s - a.s);
                root.fileResults = rows.slice(0, 40).map(x => x.r);
            }
        }
    }

    // ---- typing into the window we came from ----
    // After the launcher closes, focus goes back to that window; then wtype
    // types the text (emoji), or presses the paste keys (clipboard; terminals
    // paste with Ctrl+Shift+V). No wtype: it's just left on the clipboard.
    function typeBack(text) {
        Quickshell.execDetached(["sh", "-c",
            'sleep 0.18; command -v wtype >/dev/null && exec wtype -- "$1" || printf %s "$1" | wl-copy', "sh", text]);
    }
    function pasteBack() {
        Quickshell.execDetached(["sh", "-c", `
            sleep 0.18
            command -v wtype >/dev/null || exit 0
            app=$(niri msg -j focused-window 2>/dev/null | sed -n 's/.*"app_id":"\\([^"]*\\)".*/\\1/p')
            case "$app" in
                kitty|*terminal*|*Terminal*|foot|Alacritty|org.wezfurlong.wezterm|com.mitchellh.ghostty) wtype -M ctrl -M shift -k v -m shift -m ctrl ;;
                *) wtype -M ctrl -k v -m ctrl ;;
            esac`]);
    }

    // ---- clipboard history (cliphist; niri starts `wl-paste --watch cliphist store`) ----
    property var clipItems: []          // [{ id, text, image }]
    readonly property string thumbDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/cliphist-thumbs"
    readonly property bool clipOpen: open && mode === "clip"
    onClipOpenChanged: if (clipOpen) loadClips()
    function loadClips() {
        clipList.running = false;
        clipList.running = true;
    }
    Process {
        id: clipList
        // Previews, and a thumbnail for each image (first 30).
        command: ["sh", "-c", `
            command -v cliphist >/dev/null || { echo NOCLIPHIST; exit 0; }
            mkdir -p "$1"
            cliphist list | head -n 200 > "$1/list"
            grep -P '^\\d+\\t\\[\\[ binary data' "$1/list" | head -n 30 | while IFS="$(printf '\\t')" read -r id rest; do
                [ -s "$1/$id.png" ] || printf '%s\\t\\n' "$id" | cliphist decode > "$1/$id.png" 2>/dev/null
            done
            cat "$1/list"`, "sh", root.thumbDir]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.startsWith("NOCLIPHIST")) { root.clipItems = [{ id: "", text: "", missing: true }]; return; }
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0) continue;
                    const id = line.slice(0, tab), body = line.slice(tab + 1);
                    const img = /^\[\[ binary data .*?(png|jpe?g|webp|gif|bmp)/i.exec(body);
                    out.push({ id, text: body, image: img ? `${root.thumbDir}/${id}.png` : "" });
                }
                root.clipItems = out;
            }
        }
    }
    function clipResult(c) {
        if (c.missing) return { kind: "action", title: "Clipboard history needs cliphist",
                                subtitle: "sudo dnf install cliphist, then log in again (or restart niri)", glyph: "content_paste_off", run: () => false };
        const size = /(\d+x\d+)/.exec(c.text)?.[1] ?? "";
        return {
            kind: "clip", id: c.id,
            title: c.image ? "Image" : c.text.replace(/\s+/g, " ").trim(),
            subtitle: c.image ? size : "",
            glyph: c.image ? "image" : "content_paste", image: c.image,
            run: () => { root.useClip(c.id, true); },
            reveal: () => { root.useClip(c.id, false); }   // Shift+Enter: copy only
        };
    }
    function useClip(id, paste) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist decode | wl-copy', "sh", id]);
        if (paste) pasteBack();
    }
    function deleteClip(id) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete; rm -f "$2/$1.png"', "sh", id, thumbDir]);
        clipItems = clipItems.filter(c => c.id !== id);
    }
    readonly property var clipResults: {
        const q = query.trim().toLowerCase();
        const items = q === "" ? clipItems : clipItems.filter(c => c.text.toLowerCase().includes(q));
        return items.map(clipResult);
    }

    // ---- emoji (unicode-emoji's emoji-test.txt) ----
    property var emojis: []             // [{ char, name, group }]
    FileView {
        path: "/usr/share/unicode/emoji/emoji-test.txt"
        printErrors: false
        onLoaded: {
            const out = [];
            let group = "";
            for (const line of text().split("\n")) {
                if (line.startsWith("# group:")) { group = line.slice(9).trim(); continue; }
                const m = /; fully-qualified\s+# (\S+) E[\d.]+ (.+)$/.exec(line);
                if (!m || /skin tone/.test(m[2])) continue;
                out.push({ char: m[1], name: m[2], group });
            }
            root.emojis = out;
        }
    }
    function emojiResult(x) {
        return {
            kind: "emoji", title: cap(x.name), subtitle: x.group, emoji: x.char,
            run: () => { root.typeBack(x.char); root.used("emoji:" + x.char); },
            reveal: () => { Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", x.char]); root.used("emoji:" + x.char); }
        };
    }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
    readonly property var emojiResults: {
        if (!emojis.length)
            return [{ kind: "action", title: "Emoji search needs unicode-emoji", subtitle: "sudo dnf install unicode-emoji",
                      glyph: "mood", run: () => false }];
        const q = query.trim().toLowerCase();
        const counts = usage.counts;
        let list;
        if (q === "") {
            // Your most used first, then everything in Unicode's order.
            const top = emojis.filter(x => counts["emoji:" + x.char]).sort((a, b) => counts["emoji:" + b.char] - counts["emoji:" + a.char]).slice(0, 16);
            list = top.concat(emojis.filter(x => !top.includes(x)));
        } else {
            const words = q.split(/\s+/);
            const scored = [];
            for (const x of emojis) {
                const n = x.name.toLowerCase();
                if (!words.every(w => n.includes(w) || x.group.toLowerCase().includes(w))) continue;
                let s = n === q ? 100 : n.startsWith(q) ? 80 : new RegExp("\\b" + words[0].replace(/[^\w]/g, "")).test(n) ? 60 : 30;
                s += Math.min(20, (counts["emoji:" + x.char] ?? 0) * 4);
                scored.push({ x, s });
            }
            scored.sort((a, b) => b.s - a.s);
            list = scored.map(y => y.x);
        }
        return list.slice(0, 300).map(emojiResult);
    }

    // ---- launch counts (ranking) ----
    function used(id) {
        const c = Object.assign({}, usage.counts);
        c[id] = (c[id] ?? 0) + 1;
        usage.counts = c;
        usageFile.writeAdapter();
    }
    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher.json")
        printErrors: false
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: usage
            property var counts: ({})
        }
    }
}
