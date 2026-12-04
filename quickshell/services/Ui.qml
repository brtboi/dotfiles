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

    function focusedOutput() {
        return Niri.workspaces.find(w => w.is_focused)?.output
            ?? Quickshell.screens[0]?.name ?? "";
    }

    function openCc(output, page) {
        ccStartPage = page || "main";
        if (ccOpen) { ccPageRequested(ccStartPage); return; }
        ccOutput = output || focusedOutput();
        ccOpen = true;
    }
    signal ccPageRequested(string page)
    function closeCc() { ccOpen = false; }
    function toggleCc(output) { ccOpen ? closeCc() : openCc(output); }

    function openSettings() {
        closeCc();
        Quickshell.execDetached(["systemsettings"]);
    }

    IpcHandler {
        target: "cc"
        function toggle(): void { root.toggleCc(""); }
        function open(): void { root.openCc(""); }
        function close(): void { root.closeCc(); }
        function settings(): void { root.openSettings(); }
        function wifi(): void { root.openCc("", "wifi"); }
        function bluetooth(): void { root.openCc("", "bluetooth"); }
        function sound(): void { root.openCc("", "sound"); }
        function power(): void { root.openCc("", "power"); }
        function kdeconnect(): void { root.openCc("", "kdeconnect"); }
        function display(): void { root.openCc("", "display"); }
    }
}
