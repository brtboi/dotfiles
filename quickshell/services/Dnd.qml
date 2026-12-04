pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Do Not Disturb = mako's "do-not-disturb" mode (defined in mako/config).
Singleton {
    id: root

    property bool enabled: false

    function toggle() {
        enabled = !enabled;
        setter.command = ["makoctl", "mode", enabled ? "-a" : "-r", "do-not-disturb"];
        setter.running = true;
    }

    Process { id: setter; onExited: reader.running = true }

    Process {
        id: reader
        running: true
        command: ["makoctl", "mode"]
        stdout: StdioCollector {
            onStreamFinished: root.enabled = text.split("\n").some(l => l.trim() === "do-not-disturb")
        }
    }
}
