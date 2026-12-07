pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Which keyd layers are held right now, from `keyd listen` ("+nav",
// "-nav", "+meta", ...). Modifiers are layers too: meta, alt, control, shift.
//
// Needs access to keyd's socket: the "keyd" group (one-time setup:
//   sudo groupadd keyd && sudo usermod -aG keyd $USER && sudo systemctl restart keyd).
// `sg keyd` uses the group without logging out. Without access this
// stays empty and nothing else changes.
Singleton {
    id: root

    property var held: ({})
    readonly property bool available: listener.running && gotOutput
    property bool gotOutput: false

    function has(name) { return held[name] === true; }

    // Mod+Alt+CapsLock (the nav layer): moving columns around.
    readonly property bool moving: has("nav") && has("alt") && has("meta")

    Process {
        id: listener
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "sg", "keyd", "-c", "exec keyd listen"]
        stdout: SplitParser {
            onRead: line => {
                root.gotOutput = true;
                const name = line.slice(1).trim();
                if (line[0] === "+" || line[0] === "-") {
                    const h = Object.assign({}, root.held);
                    if (line[0] === "+") h[name] = true; else delete h[name];
                    root.held = h;
                }
            }
        }
        onExited: { root.held = {}; retry.restart(); }
    }
    // keyd restarted, or no access yet: try again now and then.
    Timer {
        id: retry
        interval: 10000
        onTriggered: listener.running = true
    }
}
