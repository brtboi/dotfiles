pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Shell-wide UI state + IPC entry points:
//   qs ipc call cc toggle        (open/close the control center)
//   qs ipc call cc wifi          (open straight to the Wi-Fi menu; also bluetooth, sound, power)
//   qs ipc call cc settings      (open system settings)
Singleton {
    id: root

    property bool ccOpen: false
    property string ccOutput: ""      // output the control center opens on
    property string ccStartPage: "main"
    property bool caffeine: false     // idle inhibitor
    // Output whose bar is renaming its workspace ("" = none); that bar takes
    // keyboard focus meanwhile.
    property string renamingOutput: ""
    // Save the inline rename (Enter, Mod+R again, or a click anywhere else).
    signal commitRename()
    // Bar popout currently pinned open ("media", "privacy", "notifs", ... or ""), and where.
    property string popout: ""
    property string popoutOutput: ""
    // Bar item the open modal popout belongs to (set by BarPopout). A click
    // on it is left to its own toggle; any other click closes the popout.
    property Item popoutAnchor: null

    // The one outside-click rule for everything that drops from the bar
    // (popouts, control center, inline rename). Called for every press on a
    // bar, and for presses on screens the open panel doesn't cover.
    //   hits(item) → whether the press landed on that bar item.
    function outsideClick(output, hits) {
        if (renamingOutput !== "" && !(renamingOutput === output && hits("rename"))) commitRename();
        if (ccOpen && !hits("status")) closeCc();
        if (popout !== "" && !(popoutOutput === output && hits(popoutAnchor))) popout = "";
        Launcher.hide();
    }
    readonly property bool anythingOpen: ccOpen || popout !== "" || renamingOutput !== "" || Launcher.open

    // Close panels/popouts when the user does something with windows from
    // the keyboard (Alt+Tab, Mod+arrows, workspace switch, overview, ...).
    // Ignored briefly after we open something (opening/closing moves focus)
    // and after our own changes that relayout windows (e.g. display scale).
    property real quietUntil: 0
    function quiet(ms) { quietUntil = Math.max(quietUntil, Date.now() + ms); }
    Connections {
        target: Niri
        function onUserAction() {
            if (Date.now() < root.quietUntil) return;
            root.ccOpen = false;
            root.popout = "";
            Launcher.hide();
            Shortcuts.hide();
            Picker.hide();
        }
    }

    function togglePopout(name, output) {
        quiet(400);
        if (popout === name) { popout = ""; return; }
        popoutOutput = output || focusedOutput();
        ccOpen = false;
        Launcher.hide();
        popout = name;
    }

    function focusedOutput() {
        return Niri.workspaces.find(w => w.is_focused)?.output
            ?? Quickshell.screens[0]?.name ?? "";
    }

    function openCc(output, page) {
        quiet(400);
        popout = "";
        ccStartPage = page || "main";
        if (ccOpen) { ccPageRequested(ccStartPage); return; }
        ccOutput = output || focusedOutput();
        Launcher.hide();
        ccOpen = true;
    }
    signal ccPageRequested(string page)
    property string ccPage: "main"   // the page the control center shows (ControlCenter sets it)
    // Bar icons: open that page, or close the panel if it's already showing it.
    function toggleCcPage(output, page) {
        if (ccOpen && ccPage === page) { closeCc(); return; }
        openCc(output, page);
    }
    function closeCc() { ccOpen = false; }
    function toggleCc(output) { ccOpen ? closeCc() : openCc(output); }

    // Start an app through niri, so it gets its own systemd scope like
    // apps from niri's binds. Started directly, it would run inside the
    // shell's (= niri's) service: the stats popout would count it as
    // "niri", and it would share the shell's fate.
    function launch(cmd) {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--"].concat(cmd));
    }

    function openSettings() {
        closeCc();
        launch(["systemsettings"]);
    }

    IpcHandler {
        target: "cc"
        function toggle(): void { root.toggleCc(""); }
        function open(): void { root.openCc(""); }
        function close(): void { root.closeCc(); }
        function isOpen(): bool { return root.ccOpen; }
        function settings(): void { root.openSettings(); }
        function wifi(): void { root.openCc("", "wifi"); }
        function bluetooth(): void { root.openCc("", "bluetooth"); }
        function sound(): void { root.openCc("", "sound"); }
        function power(): void { root.openCc("", "power"); }
        function kdeconnect(): void { root.openCc("", "kdeconnect"); }
        function display(): void { root.openCc("", "display"); }
    }

    //   qs ipc call bar media | privacy | calendar | stats | notifs   (toggle the bar popouts)
    //   qs ipc call bar rename   (rename the focused workspace inline; again = save)
    IpcHandler {
        target: "bar"
        function media(): void { root.togglePopout("media", ""); }
        function privacy(): void { root.togglePopout("privacy", ""); }
        function calendar(): void { root.togglePopout("calendar", ""); }
        function stats(): void { root.togglePopout("stats", ""); }
        function notifs(): void { root.togglePopout("notifs", ""); }
        function close(): void { root.popout = ""; }
        function rename(): void {
            if (root.renamingOutput !== "") { root.commitRename(); return; }   // again = save
            const ws = Niri.workspaces.find(w => w.is_focused);
            if (!ws) return;
            root.quiet(400);
            root.popout = "";
            root.ccOpen = false;
            root.renamingOutput = ws.output;
        }
    }
}
