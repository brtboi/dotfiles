pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Audio spectrum for the now-playing bars: runs cava (raw ASCII output)
// only while something is playing, and exposes `bars`, `count` values in
// 0..1. Without cava installed it stays empty and the bars don't show.
// Input is PulseAudio: Fedora builds cava without PipeWire input, and
// pipewire-pulse serves it.
Singleton {
    id: root

    readonly property int count: 32
    property var bars: []
    readonly property bool active: Media.player?.isPlaying ?? false

    readonly property string conf: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-cava.conf"
    readonly property string confText: [
        "[general]", `bars = ${count}`, "framerate = 30", "autosens = 1",
        "[input]", "method = pulse", "source = auto",
        "[output]", "method = raw", "raw_target = /dev/stdout", "data_format = ascii",
        "ascii_max_range = 100", "bar_delimiter = 59", "frame_delimiter = 10",
        "[smoothing]", "noise_reduction = 70",
    ].join("\n") + "\n"

    // Started and stopped by hand (a process that exits would leave a
    // `running` binding stuck at false); retried every few seconds while
    // playing, so installing cava or a cava crash recovers on its own.
    onActiveChanged: proc.running = active
    Component.onCompleted: proc.running = active
    Timer {
        id: retry
        interval: 5000
        onTriggered: if (root.active && !proc.running) proc.running = true
    }

    Process {
        id: proc
        command: ["sh", "-c", 'command -v cava >/dev/null || exit 0; printf %s "$2" > "$1" && exec cava -p "$1"', "sh", root.conf, root.confText]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";");
                const out = [];
                for (let i = 0; i < root.count; i++) out.push(Math.min(1, (Number(v[i]) || 0) / 100));
                root.bars = out;
            }
        }
        onRunningChanged: if (!running) { root.bars = []; if (root.active) retry.restart(); }
    }
}
