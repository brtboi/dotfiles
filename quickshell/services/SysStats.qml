pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// CPU / RAM / GPU usage and CPU package temperature, sampled every 2s.
// GPU busy % (Intel i915) = 1 - (time spent in RC6 sleep / wall time).
Singleton {
    id: root

    property real cpu: 0       // 0..100
    property real ram: 0       // 0..100
    property real ramUsedGiB: 0
    property real gpu: -1      // 0..100, -1 if unavailable
    property real temp: -1     // °C, -1 if unavailable

    property var prev: null

    Process {
        id: sample
        command: ["sh", "-c", `
            date +%s%3N
            head -1 /proc/stat
            grep -E '^(MemTotal|MemAvailable):' /proc/meminfo | awk '{print $2}'
            cat /sys/class/drm/card*/gt/gt0/rc6_residency_ms 2>/dev/null | head -1 || echo -
            for h in /sys/class/hwmon/hwmon*; do
                [ "$(cat $h/name)" = coretemp ] && { cat $h/temp1_input; exit; }
            done
            echo -`]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                const now = Number(l[0]);
                const cpuFields = l[1].trim().split(/\s+/).slice(1).map(Number);
                const idle = cpuFields[3] + cpuFields[4];
                const total = cpuFields.reduce((a, b) => a + b, 0);
                const memTotal = Number(l[2]), memAvail = Number(l[3]);
                const rc6 = l[4] === "-" ? NaN : Number(l[4]);
                const t = l[5] === "-" ? NaN : Number(l[5]);

                if (!isNaN(rc6) && root.gpu < 0) root.gpu = 0;
                const p = root.prev;
                if (p) {
                    const dt = total - p.total;
                    if (dt > 0) root.cpu = 100 * (1 - (idle - p.idle) / dt);
                    if (!isNaN(rc6) && now > p.now)
                        root.gpu = Math.max(0, Math.min(100, 100 * (1 - (rc6 - p.rc6) / (now - p.now))));
                }
                root.prev = { now, idle, total, rc6 };

                root.ram = 100 * (1 - memAvail / memTotal);
                root.ramUsedGiB = (memTotal - memAvail) / 1048576;
                root.temp = isNaN(t) ? -1 : t / 1000;
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sample.running = true
    }
}
