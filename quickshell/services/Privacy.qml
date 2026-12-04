pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Who is using the microphone / camera right now.
//   mic:    PipeWire recording streams (Audio.recorders)
//   camera: PipeWire video capture streams + any process holding /dev/video*
//           open directly (polled; v4l2 apps bypass PipeWire)
// Entries: { kind: "mic"|"camera", name, icon, pid (or ""), node (or null) }
Singleton {
    id: root

    // [{ pid, comm }] from the /dev/video* scan.
    property var v4lUsers: []

    readonly property var mic: Audio.recorders.map(n => ({
        kind: "mic", node: n,
        name: Audio.appName(n), icon: Audio.appIcon(n),
        pid: n.properties?.["application.process.id"] ?? "",
        bin: n.properties?.["application.process.binary"] ?? ""
    }))

    readonly property var camera: {
        const out = Audio.cameraStreams.map(n => ({
            kind: "camera", node: n,
            name: Audio.appName(n), icon: Audio.appIcon(n),
            pid: n.properties?.["application.process.id"] ?? "",
            bin: n.properties?.["application.process.binary"] ?? ""
        }));
        for (const u of v4lUsers) {
            if (out.some(o => String(o.pid) === u.pid)) continue;
            const entry = DesktopEntries.heuristicLookup(u.comm);
            out.push({ kind: "camera", node: null, pid: u.pid, bin: u.comm,
                       name: entry?.name || u.comm,
                       icon: Quickshell.iconPath(entry?.icon || u.comm, "camera-web") });
        }
        return out;
    }

    readonly property bool micActive: mic.length > 0
    readonly property bool cameraActive: camera.length > 0
    readonly property bool active: micActive || cameraActive

    function canQuit(entry) { return entry.pid !== "" || entry.bin !== ""; }
    function quit(entry) {
        if (entry.pid !== "") Quickshell.execDetached(["kill", String(entry.pid)]);
        else if (entry.bin !== "") Quickshell.execDetached(["pkill", "-x", entry.bin]);
    }
    function toggleMute(entry) {
        if (entry.node?.audio) entry.node.audio.muted = !entry.node.audio.muted;
    }

    // Processes with a camera device open. PipeWire/WirePlumber hold it on
    // behalf of portal clients, which already show up as streams above.
    Process {
        id: scan
        command: ["sh", "-c", "find /proc/[0-9]*/fd -lname '/dev/video*' 2>/dev/null | cut -d/ -f3 | sort -u | while read p; do printf '%s\\t%s\\n' \"$p\" \"$(cat /proc/$p/comm 2>/dev/null)\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const users = text.split("\n").filter(l => l.includes("\t")).map(l => {
                    const [pid, comm] = l.split("\t");
                    return { pid, comm };
                }).filter(u => !/^(pipewire|wireplumber)$/.test(u.comm));
                if (JSON.stringify(users) !== JSON.stringify(root.v4lUsers)) root.v4lUsers = users;
            }
        }
    }
    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!scan.running) scan.running = true
    }
}
