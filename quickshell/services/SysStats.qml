pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// CPU / RAM / GPU usage and CPU package temperature, sampled every 2s by
// reading /proc and sysfs directly (no subprocesses per sample).
// GPU busy % (Intel i915) = 1 - (time spent in RC6 sleep / wall time).
Singleton {
    id: root

    property real cpu: 0       // 0..100
    property real ram: 0       // 0..100
    property real ramUsedGiB: 0
    property real gpu: -1      // 0..100, -1 if unavailable
    property real temp: -1     // °C, -1 if unavailable

    // sysfs paths that vary per machine, resolved once at startup.
    property string rc6Path: ""
    property string tempPath: ""

    property var prevCpu: null
    property var prevGpu: null

    function sample() {
        stat.reload();
        meminfo.reload();
        if (rc6Path) rc6.reload();
        if (tempPath) tempFile.reload();
    }

    Process {
        running: true
        command: ["sh", "-c", `
            ls /sys/class/drm/card*/gt/gt0/rc6_residency_ms 2>/dev/null | head -1
            for h in /sys/class/hwmon/hwmon*; do
                [ "$(cat $h/name)" = coretemp ] && { echo $h/temp1_input; exit; }
            done
            echo`]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                root.rc6Path = (l[0] ?? "").trim();
                root.tempPath = (l[1] ?? "").trim();
                if (root.rc6Path) root.gpu = 0;
            }
        }
    }

    FileView {
        id: stat
        path: "/proc/stat"
        onLoaded: {
            const f = text().slice(0, text().indexOf("\n")).trim().split(/\s+/).slice(1).map(Number);
            const idle = f[3] + f[4];
            const total = f.reduce((a, b) => a + b, 0);
            const p = root.prevCpu;
            if (p && total > p.total) root.cpu = 100 * (1 - (idle - p.idle) / (total - p.total));
            root.prevCpu = { idle, total };
        }
    }

    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: {
            const t = text();
            const total = Number(t.match(/^MemTotal:\s+(\d+)/m)?.[1] ?? 0);
            const avail = Number(t.match(/^MemAvailable:\s+(\d+)/m)?.[1] ?? 0);
            if (total > 0) {
                root.ram = 100 * (1 - avail / total);
                root.ramUsedGiB = (total - avail) / 1048576;
            }
        }
    }

    FileView {
        id: rc6
        path: root.rc6Path
        onLoaded: {
            const now = Date.now();
            const v = Number(text().trim());
            const p = root.prevGpu;
            if (p && now > p.now)
                root.gpu = Math.max(0, Math.min(100, 100 * (1 - (v - p.v) / (now - p.now))));
            root.prevGpu = { now, v };
        }
    }

    FileView {
        id: tempFile
        path: root.tempPath
        onLoaded: root.temp = Number(text().trim()) / 1000
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sample()
    }
}
