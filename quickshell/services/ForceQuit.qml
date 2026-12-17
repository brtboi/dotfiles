pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Force quit (Super+Q): kills the focused window's whole app process, after
// a confirmation (overlays/ForceQuitDialog.qml).
//   qs ipc call quit ask    first press: ask; second press: do it
//   qs ipc call quit cancel
//
// The first Super+Q remembers the focused window's process and opens the
// dialog; only a second Super+Q (or Ctrl+Q in the dialog) kills it. Any
// other key, a click outside the buttons, any niri action, or 30 s cancels.
Singleton {
    id: root

    property bool open: false
    property string output: ""
    // The target, captured on the first press: { pid, appId, title, name, icon, windows }.
    property var target: null
    property real openedAt: 0
    // Seconds left before the dialog gives up by itself.
    readonly property int timeout: 30
    property int remaining: timeout
    Timer {
        interval: 1000
        repeat: true
        running: root.open
        onTriggered: if (--root.remaining <= 0) root.cancel()
    }

    function ask() {
        if (open) { confirm(); return; }
        const w = Niri.focusedWindow;
        if (!w || !w.pid || w.pid <= 1) return;
        const entry = w.app_id ? DesktopEntries.heuristicLookup(w.app_id) : null;
        let n = 0;
        for (const k in Niri.windows) if (Niri.windows[k].pid === w.pid) n++;
        target = {
            pid: w.pid,
            appId: w.app_id ?? "",
            title: w.title ?? "",
            name: entry?.name || w.app_id || "this app",
            icon: Quickshell.iconPath(entry?.icon || w.app_id || "", "application-x-executable"),
            windows: n,
        };
        Ui.quiet(400);
        Ui.closeCc();
        Ui.popout = "";
        Launcher.hide();
        Picker.hide();
        output = Ui.focusedOutput();
        openedAt = Date.now();
        remaining = timeout;
        open = true;
    }
    function cancel() { open = false; }

    // SIGTERM, then SIGKILL if it's still there a second later. Never the
    // compositor or the shell itself.
    function confirm() {
        open = false;
        if (!target) return;
        Quickshell.execDetached(["sh", "-c", `
            pid=$1
            case "$(cat /proc/$pid/comm 2>/dev/null)" in
                ""|niri|quickshell|qs) exit 0 ;;
            esac
            kill -TERM "$pid" 2>/dev/null || exit 0
            for _ in 1 2 3 4 5 6 7 8 9 10; do
                sleep 0.1
                kill -0 "$pid" 2>/dev/null || exit 0
            done
            kill -KILL "$pid" 2>/dev/null`, "sh", String(target.pid)]);
    }

    // Any other niri action (focus, workspace switch, ...) cancels. The
    // grace period skips the focus shuffle from the dialog opening.
    Connections {
        target: Niri
        function onUserAction() {
            if (root.open && Date.now() - root.openedAt > 300) root.cancel();
        }
    }

    IpcHandler {
        target: "quit"
        function ask(): void { root.ask(); }
        function cancel(): void { root.cancel(); }
    }
}
