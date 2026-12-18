pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The Settings app (settings/SettingsWindow.qml): a normal window with a
// sidebar of sections.
//   qs ipc call settings open | close | toggle | section <name>
//
// Values come from scripts/settings.py (`get`, one JSON blob) and changes
// go back through it (`set KEY VALUE`); see that script for where each
// setting is stored. The UI updates at once (values[] is changed locally
// before the script runs).
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/settings.py"
    readonly property var sections: [
        ["network", "wifi", "Network"],
        ["bluetooth", "bluetooth", "Bluetooth"],
        ["sound", "volume_up", "Sound"],
        ["display", "desktop_windows", "Display"],
        ["wallpaper", "wallpaper", "Wallpaper"],
        ["input", "mouse", "Mouse & touchpad"],
        ["keyboard", "keyboard", "Keyboard"],
        ["power", "battery_charging_full", "Power"],
        ["apps", "apps", "Default apps"],
        ["fonts", "match_case", "Fonts"],
        ["about", "info", "About"],
    ]

    property bool open: false
    property string section: "network"
    property bool navCollapsed: false    // sidebar as an icon rail
    property var values: ({})
    property var defaults: ({})
    property var fonts: ({})
    property var about: ({})
    property bool loaded: false

    function show(sec) {
        if (sec) section = sec;
        Ui.closeCc();
        Ui.popout = "";
        refresh();
        open = true;
    }
    function hide() { open = false; }

    function refresh() { getter.running = true; }

    function set(key, value) {
        const v = Object.assign({}, values);
        v[key] = value;
        values = v;
        Quickshell.execDetached(["python3", script, "set", key, JSON.stringify(value)]);
    }
    function setDefault(kind, id) {
        const d = Object.assign({}, defaults);
        d[kind] = Object.assign({}, d[kind], { current: id });
        defaults = d;
        Quickshell.execDetached(["python3", script, "set", "defaults." + kind, JSON.stringify(id)]);
    }
    function setFont(kind, family, size) {
        const f = Object.assign({}, fonts);
        if (kind === "ui") { f.ui = family; f.uiSize = size; } else { f.mono = family; f.monoSize = size; }
        fonts = f;
        Quickshell.execDetached(["python3", script, "set", "fonts." + kind, JSON.stringify({ family, size })]);
    }

    // "Save layout" on the Display page; result: saved | unchanged | invalid.
    property string displaySave: ""
    function saveDisplays() { displaySave = "saving"; saver.running = true; }
    Process {
        id: saver
        command: ["python3", root.script, "save-displays"]
        stdout: StdioCollector { onStreamFinished: root.displaySave = text.trim() || "invalid" }
    }

    Process {
        id: getter
        command: ["python3", root.script, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.values = d.values;
                    root.defaults = d.defaults;
                    root.fonts = d.fonts;
                    root.about = d.about;
                    root.loaded = true;
                } catch (e) { console.warn("settings: " + e); }
            }
        }
    }

    IpcHandler {
        target: "settings"
        function open(): void { root.show(""); }
        function close(): void { root.hide(); }
        function toggle(): void { root.open ? root.hide() : root.show(""); }
        function section(name: string): void { root.show(name); }
    }
}
