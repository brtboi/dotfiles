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

    function lock() {
        authState = "idle";
        message = "";
        locked = true;
        Ui.closeCc();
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
        config: "login"             // /etc/pam.d/login (what swaylock's PAM file included)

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
                root.authState = "idle";
                root.locked = false;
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
