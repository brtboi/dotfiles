pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Every keyboard shortcut on the system, for the shortcut viewer (Super+/,
// overlays/ShortcutViewer.qml):
//   qs ipc call keys toggle | open | close
//   qs ipc call keys layer super+shift   (open on that modifier layer)
//
// Sources, read live:
//   - niri binds (~/.config/niri/binds.kdl), titled from hotkey-overlay-title
//     or, failing that, from the action;
//   - keyd (/etc/keyd/default.conf): Super tap, the Caps Lock "nav" layer,
//     keyd's emergency stop;
//   - things niri and the kernel do on their own (Ctrl+Alt+F1…F12);
//   - the usual in-app shortcuts (Ctrl+C, Ctrl+T, ...), so a combo that
//     looks free globally but every app uses still shows as taken.
//
// Each entry: { mods: ["super", "ctrl", "alt", "shift", "caps"] (sorted),
//   key (lower-case niri key name, or a pseudo key like "wheelscrollup"),
//   title, cat (see `categories`), source }.
Singleton {
    id: root

    property bool open: false
    property string output: ""
    // Modifiers clicked on (stay on until clicked again), on top of the
    // ones actually held (KeyLayers, from keyd).
    property var latched: ({})

    function show() {
        Ui.quiet(400);
        Ui.closeCc();
        Ui.popout = "";
        Launcher.hide();
        latched = {};
        output = Ui.focusedOutput();
        open = true;
    }
    function hide() { open = false; }
    function toggle() { open ? hide() : show(); }
    function toggleLatch(m) {
        const l = Object.assign({}, latched);
        if (l[m]) delete l[m]; else l[m] = true;
        latched = l;
    }

    IpcHandler {
        target: "keys"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        // Open on a layer, e.g. "super" or "ctrl+shift".
        function layer(mods: string): void {
            if (!root.open) root.show();
            const l = {};
            for (const m of mods.split("+")) if (root.modOrder.includes(m)) l[m] = true;
            root.latched = l;
        }
    }

    // Modifier order everywhere (chips, combos, sorting).
    readonly property var modOrder: ["super", "ctrl", "alt", "shift", "caps"]
    readonly property var modLabel: ({ super: "Super", ctrl: "Ctrl", alt: "Alt", shift: "Shift", caps: "Caps" })

    // Held right now (keyd layer names → ours) plus latched.
    readonly property var activeMods: {
        const h = KeyLayers.held;
        const on = { super: h.meta, ctrl: h.control, alt: h.alt, shift: h.shift, caps: h.nav };
        return modOrder.filter(m => on[m] || latched[m]);
    }

    // Category order = list order. Colors are the one place outside Colors
    // roles: they only have to be told apart (see DESIGN.md).
    readonly property var categories: [
        { id: "shell",    name: "Shell",            color: "#c9a7ff" },
        { id: "apps",     name: "Launch apps",      color: "#7cb7ff" },
        { id: "window",   name: "Windows",          color: "#5ed6c0" },
        { id: "navigate", name: "Focus & navigate", color: "#a9dd72" },
        { id: "move",     name: "Move",             color: "#ffc46b" },
        { id: "shot",     name: "Screenshots",      color: "#ff8fc6" },
        { id: "hardware", name: "Media & hardware", color: "#e3a68c" },
        { id: "session",  name: "Session",          color: "#ff7b72" },
        { id: "caps",     name: "Caps Lock layer",  color: "#e6dc8a" },
        { id: "inapp",    name: "In most apps",     color: "#8f949c" },
    ]
    function category(id) { return categories.find(c => c.id === id) ?? categories[categories.length - 1]; }

    // ---------- key names ----------
    // niri / keyd / xkb spellings → the ids the keyboard drawing uses.
    readonly property var keyAlias: ({
        mod: "super", super: "super", super_l: "super", meta: "super", leftmeta: "super",
        control: "ctrl", ctrl: "ctrl", control_l: "ctrl", alt_l: "alt", shift_l: "shift",
        enter: "return", esc: "escape", backspace: "backspace", capslock: "caps_lock",
        dot: "period", pageup: "page_up", pagedown: "page_down", prior: "page_up", next: "page_down",
        "`": "grave", "-": "minus", "=": "equal", "[": "bracketleft", "]": "bracketright",
        "\\": "backslash", ";": "semicolon", "'": "apostrophe", ",": "comma", ".": "period", "/": "slash",
        plus: "equal",
    })
    function normKey(k) { const l = String(k).toLowerCase(); return keyAlias[l] ?? l; }

    readonly property var keyLabels: ({
        escape: "Esc", print: "PrtSc", delete: "Del", grave: "`", minus: "-", equal: "=",
        backspace: "Backspace", tab: "Tab", bracketleft: "[", bracketright: "]", backslash: "\\",
        caps_lock: "Caps", semicolon: ";", apostrophe: "'", return: "Enter", shift: "Shift",
        comma: ",", period: ".", slash: "/", ctrl: "Ctrl", super: "Super", alt: "Alt",
        space: "Space", left: "←", right: "→", up: "↑", down: "↓",
        home: "Home", end: "End", page_up: "PgUp", page_down: "PgDn",
        wheelscrollup: "Scroll ↑", wheelscrolldown: "Scroll ↓",
        wheelscrollleft: "Scroll ←", wheelscrollright: "Scroll →",
        mouseleft: "Left click", mouseright: "Right click", mousemiddle: "Middle click",
        mouseforward: "Mouse fwd", mouseback: "Mouse back",
        xf86audioraisevolume: "Vol +", xf86audiolowervolume: "Vol −", xf86audiomute: "Mute",
        xf86audiomicmute: "Mic mute", xf86audioplay: "Play", xf86audiopause: "Pause",
        xf86audiostop: "Stop", xf86audionext: "Next", xf86audioprev: "Prev",
        xf86monbrightnessup: "Bright +", xf86monbrightnessdown: "Bright −",
        supertap: "Super (tap)",
    })
    function keyLabel(k) {
        if (keyLabels[k] !== undefined) return keyLabels[k];
        if (/^f\d+$/.test(k)) return k.toUpperCase();
        return k.length === 1 ? k.toUpperCase() : k.charAt(0).toUpperCase() + k.slice(1);
    }
    function comboText(e) { if (e.combo) return e.combo; return e.mods.map(m => modLabel[m]).concat([keyLabel(e.key)]).join("+"); }

    // ---------- niri binds ----------
    property var niriEntries: []
    FileView {
        id: bindsFile
        path: Quickshell.env("HOME") + "/.config/niri/binds.kdl"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.niriEntries = root.parseNiri(text())
    }

    function stripTags(s) { return s.replace(/<[^>]+>/g, ""); }
    function cap(s) { return s ? s.charAt(0).toUpperCase() + s.slice(1) : s; }

    function parseNiri(src) {
        const start = src.indexOf("binds {");
        if (start < 0) return [];
        const lines = src.slice(start + 7).split("\n").filter(l => !/^\s*\/\//.test(l));
        const body = lines.join("\n");
        const re = /([A-Za-z0-9_+]+)((?:\s+[a-z-]+=(?:"[^"]*"|\S+))*)\s*\{([^}]*)\}/g;
        const raw = [];
        let m;
        while ((m = re.exec(body)) !== null) {
            const parts = m[1].split("+");
            const key = normKey(parts.pop());
            const mods = [];
            for (const p of parts) {
                const n = normKey(p);
                const id = n === "super" ? "super" : n === "ctrl" ? "ctrl" : n === "alt" ? "alt" : n === "shift" ? "shift" : null;
                if (id && !mods.includes(id)) mods.push(id);
            }
            const t = /hotkey-overlay-title=(?:"([^"]*)"|(null))/.exec(m[2]);
            const action = m[3].trim().replace(/;\s*$/, "").replace(/\s+/g, " ");
            raw.push({ mods: modOrder.filter(x => mods.includes(x)), key, action,
                       title: t && t[1] !== undefined ? stripTags(t[1]) : null });
        }
        // Titles for the untitled ones: same action as a titled bind, or a
        // numbered sibling ("Super+1…9: go to column N" → "Go to column 4").
        const byAction = {};
        for (const r of raw) if (r.title) byAction[r.action] = r.title;
        const out = [];
        for (const r of raw) {
            let title = r.title;
            if (title && /…/.test(title) && title.includes(":")) title = title.replace(/^[^:]*:\s*/, "");
            if (!title) title = byAction[r.action];
            const verb = r.action.split(" ")[0];
            const arg = r.action.split(" ")[1] ?? "";
            if (/\bN\b/.test(title ?? "") && /^\d+$/.test(arg)) title = title.replace(/\bN\b/, arg);
            if (!title || /^[^:]*…/.test(title)) {
                const sib = raw.find(x => x.title && x.title.includes(":") && x.action.split(" ")[0] === verb);
                if (sib && /^\d+$/.test(arg)) title = sib.title.replace(/^[^:]*:\s*/, "").replace(/\bN\b/, arg);
            }
            if (!title) title = describe(r.action, r.key);
            if (r.key === "xf86launch9") { out.push({ mods: [], key: "supertap", title: cap(title.replace(/^Tap Super:\s*/i, "")), cat: "shell", source: "niri + keyd" }); continue; }
            out.push({ mods: r.mods, key: r.key, title: cap(title), cat: categorize(r.action, r.key), source: "niri" });
        }
        return out;
    }

    // A readable name for an untitled bind.
    readonly property var keyTitles: ({
        xf86audioraisevolume: "Volume up", xf86audiolowervolume: "Volume down", xf86audiomute: "Mute",
        xf86audiomicmute: "Mute microphone", xf86audioplay: "Play / pause", xf86audiopause: "Play / pause",
        xf86audiostop: "Stop playback", xf86audionext: "Next track", xf86audioprev: "Previous track",
        xf86monbrightnessup: "Brightness up", xf86monbrightnessdown: "Brightness down",
    })
    readonly property var ipcTitles: ({
        "snip open": "Snip (drag = selection, Space = screen)", "snip screen": "Screenshot the whole screen",
        "snip window": "Screenshot the focused window", "keys toggle": "Show these shortcuts",
        "cc toggle": "Control center", "launcher toggle": "Launcher",
    })
    function describe(action, key) {
        if (keyTitles[key]) return keyTitles[key];
        const ipc = /^spawn "qs" "ipc" "call" "([^"]+)" "([^"]+)"/.exec(action);
        if (ipc) return ipcTitles[`${ipc[1]} ${ipc[2]}`] ?? `Shell: ${ipc[1]} ${ipc[2]}`;
        if (action === 'spawn "true"') return "Nothing (swallowed)";
        const script = /scripts\/([\w-]+) (\w+)/.exec(action);
        if (script) {
            const names = { "niri-snap": "Snap", "column-size": "Window size", "niri-apps": "App" };
            return `${names[script[1]] ?? script[1]} ${script[2]}`;
        }
        const sp = /^spawn(?:-sh)? "([^"]+)"/.exec(action);
        if (sp) return `Run ${sp[1].split(" ")[0].split("/").pop()}`;
        const [verb, ...args] = action.split(" ");
        return verb.replace(/-/g, " ") + (args.length ? " " + args.join(" ").replace(/"/g, "") : "");
    }

    function categorize(action, key) {
        if (key.startsWith("xf86") || /wpctl|playerctl|brightnessctl/.test(action)) return "hardware";
        if (/"snip"|screenshot/.test(action)) return "shot";
        if (/^(quit|toggle-keyboard-shortcuts-inhibit|power-off-monitors)|scripts\/lock/.test(action)) return "session";
        if (/^move-/.test(action)) return "move";
        if (/^focus-/.test(action) || key.startsWith("wheel")) return "navigate";
        if (/^(close-window|maximize|fullscreen|set-column-width|set-window-height|center-|toggle-window-floating|reset-window|switch-preset)|niri-snap|column-size/.test(action)) return "window";
        if (/^spawn "qs"|show-hotkey-overlay|toggle-overview|launcher/.test(action)) return "shell";
        if (/^spawn/.test(action)) return "apps";
        return "window";
    }

    // ---------- keyd ----------
    property var keydEntries: []
    FileView {
        path: "/etc/keyd/default.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.keydEntries = root.parseKeyd(text())
    }
    readonly property var keydTargets: ({
        up: "↑ Up", down: "↓ Down", left: "← Left", right: "→ Right", home: "Home", end: "End",
        pageup: "Page up", pagedown: "Page down", scrollup: "Scroll up", scrolldown: "Scroll down",
        leftmouse: "Left mouse button (hold to drag)", rightmouse: "Right mouse button",
        middlemouse: "Middle mouse button",
    })
    // keyd's nav layers as { "nav": {key: target}, "nav+alt": {...}, ... }.
    property var navMaps: ({})
    function parseKeyd(src) {
        const out = [];
        const maps = {};
        let section = "";
        for (let line of src.split("\n")) {
            line = line.replace(/#.*/, "").trim();
            if (!line) continue;
            const sec = /^\[(.+)\]$/.exec(line);
            if (sec) { section = sec[1]; continue; }
            const kv = /^(\S+)\s*=\s*(.+)$/.exec(line);
            if (!kv) continue;
            const layer = section.split("+");
            if (layer[0] !== "nav") continue;
            let to = kv[2].replace(/^macro\((.*)\)$/, "$1").trim();
            (maps[section] = maps[section] ?? {})[normKey(kv[1])] = to;
            const title = keydTargets[to] ?? `Types ${to}`;
            const mods = ["caps"].concat(layer.slice(1).map(m => m === "control" ? "ctrl" : m === "meta" ? "super" : m));
            out.push({ mods: modOrder.filter(x => mods.includes(x)), key: normKey(kv[1]), title, cat: "caps", source: "keyd" });
        }
        navMaps = maps;
        return out;
    }

    // ---------- built in, and the usual in-app ones ----------
    function e(combo, title, cat, source) {
        const parts = combo.split("+");
        const key = normKey(parts.pop());
        const mods = parts.map(p => normKey(p));
        return { mods: modOrder.filter(x => mods.includes(x)), key, title, cat, source };
    }
    readonly property var fixedEntries: {
        const out = [
            { mods: [], key: "keydpanic", combo: "Backspace+Esc+Enter", title: "Emergency stop for keyd (all three at once)", cat: "session", source: "keyd" },
        ];
        // niri's own mouse gestures (not in binds.kdl).
        out.push(e("Super+MouseLeft", "Drag to move a window", "move", "niri"));
        out.push(e("Super+MouseRight", "Drag to resize a window", "window", "niri"));
        for (let i = 1; i <= 12; i++)
            out.push(e(`Ctrl+Alt+F${i}`, `Switch to virtual terminal ${i}`, "session", "kernel"));
        const apps = [
            ["Ctrl+C", "Copy"], ["Ctrl+X", "Cut"], ["Ctrl+V", "Paste"], ["Ctrl+Z", "Undo"],
            ["Ctrl+Shift+Z", "Redo"], ["Ctrl+Y", "Redo"], ["Ctrl+A", "Select all"], ["Ctrl+S", "Save"],
            ["Ctrl+Shift+S", "Save as"], ["Ctrl+O", "Open"], ["Ctrl+P", "Print / command palette"],
            ["Ctrl+F", "Find"], ["Ctrl+H", "Replace / history"], ["Ctrl+G", "Find next"],
            ["Ctrl+N", "New window"], ["Ctrl+Shift+N", "New private window / folder"],
            ["Ctrl+T", "New tab"], ["Ctrl+W", "Close tab"], ["Ctrl+Shift+T", "Reopen closed tab"],
            ["Ctrl+Tab", "Next tab"], ["Ctrl+Shift+Tab", "Previous tab"], ["Ctrl+Q", "Quit app"],
            ["Ctrl+R", "Reload"], ["F5", "Reload"], ["Ctrl+L", "Address bar"], ["Ctrl+D", "Bookmark"],
            ["Ctrl+B", "Bold / sidebar"], ["Ctrl+I", "Italic"], ["Ctrl+U", "Underline / view source"],
            ["Ctrl+K", "Search bar / link"], ["Ctrl+E", "Search bar"], ["Ctrl+J", "Downloads / panel"],
            ["Ctrl+Equal", "Zoom in"], ["Ctrl+Minus", "Zoom out"], ["Ctrl+0", "Reset zoom"],
            ["Ctrl+9", "Go to last tab"],
            ["Ctrl+Shift+I", "Developer tools"], ["Ctrl+Shift+P", "Command palette (VS Code)"],
            ["Ctrl+Shift+C", "Copy (terminal)"], ["Ctrl+Shift+V", "Paste (terminal)"],
            ["Ctrl+Left", "Previous word"], ["Ctrl+Right", "Next word"], ["Ctrl+BackSpace", "Delete word"],
            ["Ctrl+Home", "Go to start"], ["Ctrl+End", "Go to end"],
            ["Alt+Left", "Back"], ["Alt+Right", "Forward"], ["Alt+Home", "Home page"],
            ["Alt+Up", "Up a folder (Dolphin) / move line"], ["Alt+Down", "Move line down"],
            ["F1", "Help"], ["F2", "Rename"], ["F3", "Find next"], ["F6", "Address bar"],
            ["F11", "Full screen (app)"], ["F12", "Developer tools"], ["Ctrl+Slash", "Toggle comment"],
            ["Ctrl+Shift+F", "Find in files"], ["Ctrl+Shift+E", "Explorer (VS Code)"],
            ["Ctrl+Shift+Equal", "Bigger font (terminal)"], ["Ctrl+Shift+Minus", "Smaller font (terminal)"],
        ];
        for (let i = 1; i <= 8; i++) apps.push([`Ctrl+${i}`, `Go to tab ${i}`]);
        for (let i = 1; i <= 9; i++) apps.push([`Alt+${i}`, `Go to tab ${i} (Firefox, kitty)`]);
        for (const [c, t] of apps) out.push(e(c, t, "inapp", "apps"));
        return out;
    }

    // Caps + other modifiers: keyd passes the held modifiers through, so
    // Caps+Super+I is really Super+Up. Work those out from what the target
    // combo does ([nav+alt] replaces Alt's meaning: Caps+Alt+Y = PgUp).
    readonly property var navTargets: ({
        up: "up", down: "down", left: "left", right: "right", home: "home", end: "end",
        pageup: "page_up", pagedown: "page_down", scrollup: "wheelscrollup", scrolldown: "wheelscrolldown",
        leftmouse: "mouseleft", rightmouse: "mouseright", middlemouse: "mousemiddle",
    })
    readonly property var capsEntries: {
        const base = navMaps["nav"] ?? {};
        const alt = navMaps["nav+alt"] ?? {};
        const shift = navMaps["nav+shift"] ?? {};
        const direct = niriEntries.concat(fixedEntries);
        const find = (mods, key) => direct.filter(x => x.mods.join("+") === mods.join("+") && x.key === key)
                                          .sort((a, b) => (a.cat === "inapp") - (b.cat === "inapp"))[0];
        const out = [];
        const extras = ["super", "ctrl", "alt", "shift"];
        for (let bits = 1; bits < 16; bits++) {
            const X = extras.filter((_, i) => bits & (1 << i));
            const keys = new Set(Object.keys(base).concat(Object.keys(alt)));
            for (const key of keys) {
                let to, pass;
                if (X.includes("alt") && alt[key] !== undefined) { to = alt[key]; pass = X.filter(m => m !== "alt"); }
                else if (X.includes("shift") && shift[key] !== undefined) continue;   // listed from keyd itself
                else if (base[key] !== undefined) { to = base[key]; pass = X; }
                else continue;
                if (!pass.length) continue;                                           // listed from keyd itself
                const target = navTargets[to];
                if (!target) continue;                                                // brackets etc.
                const via = { mods: pass, key: target };
                const hit = find(pass, target);
                out.push({
                    mods: modOrder.filter(m => m === "caps" || X.includes(m)), key,
                    title: hit ? `${hit.title} (= ${comboText(via)})` : `Sends ${comboText(via)}`,
                    short: hit ? shortTitle(hit) : comboText(via).replace("Left click", "L-click").replace("Right click", "R-click"),
                    cat: hit ? hit.cat : "caps", source: "keyd",
                });
            }
        }
        return out;
    }

    // Short captions for the keyboard drawing.
    readonly property var shortNames: ({
        "Files (Dolphin)": "Dolphin", "Files (yazi)": "yazi", "Terminal (kitty)": "Terminal",
        "Toggle keyboard shortcuts inhibit": "Inhibit keys", "Reopen last closed app": "Reopen app",
        "Focus external monitor": "External monitor", "Focus main monitor (laptop)": "Laptop monitor",
        "Move column to main monitor": "Column → laptop", "Move column to external monitor": "Column → external",
        "Left mouse button (hold to drag)": "Left click", "Right mouse button": "Right click",
        "Snip (drag = selection, Space = screen)": "Snip", "Screenshot the whole screen": "Screen shot",
        "Screenshot the focused window": "Window shot", "Window full width": "Full width",
        "Developer tools": "Dev tools", "Drag to move a window": "Drag: move", "Drag to resize a window": "Drag: resize", "New private window / folder": "Private window",
    })
    function shortTitle(x) {
        if (x.short) return x.short;
        const t = x.title;
        if (shortNames[t]) return shortNames[t];
        let s = t.replace(/\s*\([^)]*\)/g, "")          // (details)
                 .replace(/:.*$/, "")                      // "Snap ↑: bottom½ → …"
                 .replace(/\s+\/\s+.*$/, "")            // "Bold / sidebar"
                 .replace(/^Set column width\s*/i, "Width ")
                 .replace(/^Move window /, "Move ")
                 .replace(/^Focus column /, "Focus ")
                 .replace(/^Move column to position /, "Column to #")
                 .replace(/^Move column to workspace /, "Column → ws ")
                 .replace(/^Focus workspace /, "Workspace ")
                 .replace(/^Switch to virtual terminal /, "TTY ")
                 .replace(/^Go to /, "")
                 .replace(/^Types /, "");
        return cap(s.trim()) || t;
    }

    readonly property var entries: niriEntries.concat(keydEntries, capsEntries, fixedEntries)

    // What a key does in a modifier layer: the global entry first, then the
    // in-app one. mods: sorted array.
    readonly property var layerIndex: {
        const idx = {};
        for (const x of entries) {
            const k = x.mods.join("+") + "|" + x.key;
            (idx[k] = idx[k] ?? []).push(x);
        }
        for (const k in idx) idx[k].sort((a, b) => (a.cat === "inapp") - (b.cat === "inapp"));
        return idx;
    }
    function at(mods, key) { return layerIndex[mods.join("+") + "|" + key] ?? []; }

    // Keys used by anything, in any layer (for the dimmed overview).
    readonly property var anyLayer: {
        const idx = {};
        for (const x of entries) if (x.cat !== "inapp" && !idx[x.key]) idx[x.key] = x;
        return idx;
    }
}
