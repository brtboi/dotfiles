import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import "../services"

// Session lock (ext-session-lock) with PAM auth. Lock with:
//   qs ipc call lock lock          (niri/scripts/lock.sh wraps this and starts qs if needed)
//   qs ipc call lock preview       (shows the UI for 8s WITHOUT locking, for styling)
//
// If this shell ever crashes while locked, niri keeps the screen locked
// (by design, shown red). qs-supervise restarts the shell, and a marker in
// $XDG_RUNTIME_DIR (present while locked) makes the new shell lock again
// right away. If that ever fails, recover from a TTY (Ctrl+Alt+F3), then
// switch back and unlock:
//   WAYLAND_DISPLAY=wayland-1 ~/.config/niri/scripts/lock.sh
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
    // A message about the fingerprint for the lock screen to show (under
    // the password hint): misses and scan hints for a few seconds, and
    // "not responding" for as long as the reader is out.
    property string fprintNote: ""
    property bool fprintNoteError: false
    function note(text, error, sticky) {
        fprintNote = text;
        fprintNoteError = error;
        if (sticky) noteClear.stop(); else noteClear.restart();
    }
    Timer { id: noteClear; interval: 3000; onTriggered: root.fprintNote = "" }
    property bool fprintNoMatch: false   // this attempt said "Failed to match"
    property real fprintStarted: 0

    // Present while locked, so a shell restarted after a crash re-locks.
    readonly property string marker: Quickshell.env("XDG_RUNTIME_DIR") + "/qs-locked"
    function setMarker(on) {
        Quickshell.execDetached(on ? ["touch", marker] : ["rm", "-f", marker]);
    }
    Process {
        running: true
        command: ["test", "-e", root.marker]
        onExited: code => { if (code === 0 && !root.locked) root.lock(); }
    }

    function lock() {
        authState = "idle";
        message = "";
        fprintErrors = 0;
        fprintNote = "";
        locked = true;
        setMarker(true);
        Ui.closeCc();
        startFprint();
    }
    function unlock() {
        locked = false;
        fprintNote = "";
        setMarker(false);
        authState = "idle";
        fprintRetry.stop();
        if (fprint.active) fprint.abort();
        if (pam.active) pam.abort();
        fprintState = "off";
    }
    function startFprint() {
        if (!locked || !fprintEnrolled || fprint.active) return;
        if (fprintState === "off" && fprintNote !== "") fprintNote = "";   // reader back
        fprintState = "scanning";
        fprintNoMatch = false;
        fprintStarted = Date.now();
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

        onPamMessage: {
            if (message.indexOf("Failed to match") >= 0) { root.fprintNoMatch = true; return; }
            // fprintd's own hints about a bad scan ("Remove your finger,
            // and try again", "finger not centered", ...); the normal
            // "Place/Swipe your finger" prompt isn't news.
            if (!/^(place|swipe|scan) your/i.test(message)) root.note(message, false);
        }
        onCompleted: result => {
            if (!root.locked) return;
            if (result === PamResult.Success) { root.unlock(); return; }
            if (root.fprintNoMatch) {
                // A finger that isn't enrolled: flash red, listen again.
                root.fprintErrors = 0;
                root.fprintState = "failed";
                root.note("Fingerprint not recognized. Try again", true);
                fprintRetry.interval = 900;
            } else if (Date.now() - root.fprintStarted > 20000) {
                // The 30s scan window ran out: just listen again.
                root.fprintErrors = 0;
                root.fprintState = "scanning";
                fprintRetry.interval = 100;
            } else {
                // An error, or the reader isn't ready (fprintd says "Cannot
                // run while suspended" around sleep/resume): retry quietly.
                root.retryQuietly();
                return;
            }
            fprintRetry.restart();
        }
        onError: err => { if (root.locked) root.retryQuietly(); }
    }
    // Back off 0.5s, 2s, 4s ... up to 10s, never giving up: the reader can
    // take a while to come back after resume. Back to the plain lock icon
    // while it's not answering.
    function retryQuietly() {
        fprintErrors++;
        fprintState = fprintErrors > 2 ? "off" : "scanning";
        if (fprintErrors === 3) note("Fingerprint reader not responding. Use your password", true, true);
        fprintRetry.interval = fprintErrors === 1 ? 500 : Math.min(10000, 2000 * (fprintErrors - 1));
        fprintRetry.restart();
    }

    // Does this user have a fingerprint enrolled?
    Process {
        running: true
        command: ["sh", "-c", "fprintd-list \"$USER\" 2>/dev/null | grep -q ' - #' && echo yes"]
        stdout: StdioCollector { onStreamFinished: { root.fprintEnrolled = text.trim() === "yes"; root.startFprint(); } }
    }

    // niri can refuse a new lock for a moment after a crash: it still sees
    // the dead shell's lock as active while the crash dump is being written
    // ("already locked with an active client"), and the screen stays red.
    // So until niri confirms the lock (secure), keep asking again.
    Timer {
        interval: 1500
        repeat: true
        running: root.locked && !sessionLock.secure
        onTriggered: {
            sessionLock.locked = false;
            sessionLock.locked = Qt.binding(() => root.locked);
        }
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
