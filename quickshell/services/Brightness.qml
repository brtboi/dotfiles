pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Backlight level from sysfs; set through brightnessctl (no root needed).
Singleton {
    id: root

    property string device: ""
    property real max: 0
    property real current: 0
    readonly property bool available: device !== "" && max > 0
    readonly property real value: available ? current / max : 0   // 0..1

    function refresh() { if (device) level.reload(); }

    function set(v) {
        v = Math.max(0.01, Math.min(1, v));
        current = v * max;                      // optimistic, so sliders feel instant
        pending = Math.round(v * 100);
        if (!writer.running) flush();
    }

    property int pending: -1
    function flush() {
        if (pending < 0) return;
        writer.command = ["brightnessctl", "-q", "set", pending + "%"];
        pending = -1;
        writer.running = true;
    }

    Process {
        id: writer
        onExited: root.flush()     // coalesce rapid slider moves
    }

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do echo $d; cat $d/max_brightness; exit; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                if (l.length >= 2) {
                    root.max = Number(l[1]);
                    root.device = l[0];
                }
            }
        }
    }

    FileView {
        id: level
        path: root.device ? root.device + "/brightness" : ""
        onLoaded: if (!writer.running && root.pending < 0) root.current = Number(text().trim())
    }

    // sysfs can't be watched with inotify; poll lightly.
    Timer {
        interval: Ui.ccOpen ? 500 : 3000
        running: root.device !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
