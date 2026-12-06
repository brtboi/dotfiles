import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import "../services"

// Session lock (ext-session-lock) with PAM auth. Lock with:
//   qs ipc call lock lock          (niri/scripts/lock wraps this and starts qs if needed)
//   qs ipc call lock preview       (shows the UI for 8s WITHOUT locking, for styling)
//
// If this shell ever crashes while locked, niri keeps the screen locked
// (by design). Recover from a TTY (Ctrl+Alt+F3), then switch back and unlock:
//   WAYLAND_DISPLAY=wayland-1 ~/.config/niri/scripts/lock
Scope {
    id: root

    // Shared by every monitor's surface.
    property bool locked: false
    property string authState: "idle"    // idle | checking | failed
    property string message: ""
    property string pending: ""
    property string fullName: ""

    // Fingerprint runs in parallel with the password, from the moment the
    // screen locks: touch the sensor any time, or type the password (checked
    // without waiting for the fingerprint step). Both use PAM files in
    // lock/pam/, so the system's own login/sudo setup is untouched.
    readonly property string pamDir: Quickshell.shellDir + "/lock/pam"
    property bool fprintEnrolled: false
    property string fprintState: "off"   // off | scanning | failed
    property int fprintErrors: 0

    function lock() {
        authState = "idle";
        message = "";
        fprintErrors = 0;
        locked = true;
        Ui.closeCc();
        startFprint();
    }
    function unlock() {
        locked = false;
        authState = "idle";
        fprintRetry.stop();
        if (fprint.active) fprint.abort();
        if (pam.active) pam.abort();
        fprintState = "off";
    }
    function startFprint() {
        if (!locked || !fprintEnrolled || fprint.active) return;
        fprintState = "scanning";
        fprint.start();
    }
    // Restart after a miss/timeout; back off if the reader keeps erroring
    // (e.g. right after resume), and give up after a few errors.
    Timer {
        id: fprintRetry
        onTriggered: root.startFprint()
    }

    function submit(password) {
        if (authState === "checking" || password === "") return;
        pending = password;
        authState = "checking";
        message = "";
        pam.start();
    }

    PamContext {
        id: pam
        configDirectory: root.pamDir
        config: "password"

        onPamMessage: {
            if (responseRequired) {
                respond(root.pending);
                root.pending = "";
            } else if (messageIsError) {
                root.message = message;
            }
        }
        onCompleted: result => {
            root.pending = "";
            if (result === PamResult.Success) {
                root.unlock();
            } else {
                root.authState = "failed";
                root.message = root.message || "Wrong password";
            }
        }
        onError: err => {
            root.pending = "";
            root.authState = "failed";
            root.message = "Authentication error";
        }
    }

    PamContext {
        id: fprint
        configDirectory: root.pamDir
        config: "fingerprint"

        onCompleted: result => {
            if (!root.locked) return;
            if (result === PamResult.Success) { root.unlock(); return; }
            // No match or timed out: flash, then listen again.
            root.fprintErrors = 0;
            root.fprintState = "failed";
            fprintRetry.interval = 900;
            fprintRetry.restart();
        }
        onError: err => {
            if (!root.locked) return;
            root.fprintErrors++;
            root.fprintState = root.fprintErrors > 5 ? "off" : "scanning";
            if (root.fprintErrors <= 5) { fprintRetry.interval = 2000 * root.fprintErrors; fprintRetry.restart(); }
        }
    }

    // Does this user have a fingerprint enrolled?
    Process {
        running: true
        command: ["sh", "-c", "fprintd-list \"$USER\" 2>/dev/null | grep -q ' - #' && echo yes"]
        stdout: StdioCollector { onStreamFinished: { root.fprintEnrolled = text.trim() === "yes"; root.startFprint(); } }
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        WlSessionLockSurface {
            color: "black"
            LockSurface {
                anchors.fill: parent
                lock: root
            }
        }
    }

    // Preview: same UI in a normal overlay window; never locks the session.
    property bool previewing: false
    Variants {
        model: root.previewing ? [Quickshell.screens[0]] : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            LockSurface { anchors.fill: parent; lock: root; preview: true }
        }
    }
    Timer { running: root.previewing; interval: 8000; onTriggered: root.previewing = false }

    Process {
        running: true
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector { onStreamFinished: root.fullName = text.trim() }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { root.lock(); }
        function preview(): void { root.previewing = true; }
        // true once niri confirms every output is covered by the lock.
        function isLocked(): bool { return sessionLock.secure; }
    }
}
