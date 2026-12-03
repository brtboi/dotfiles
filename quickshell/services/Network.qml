pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Connection summary from nmcli; refreshed whenever `nmcli monitor` reports a change.
Singleton {
    id: root

    property string type: "none"     // "wifi" | "ethernet" | "none"
    property string ssid: ""
    property int signal: 0

    readonly property string icon: {
        if (type === "ethernet") return "lan";
        if (type !== "wifi") return "wifi_off";
        if (signal >= 60) return "wifi";
        if (signal >= 30) return "wifi_2_bar";
        return "wifi_1_bar";
    }

    function refresh() { query.running = true; }

    Process {
        id: query
        command: ["sh", "-c",
            "nmcli -t -f TYPE,STATE dev | grep -m1 -E '^(ethernet|wifi):connected$' | cut -d: -f1; " +
            "nmcli -t -f ACTIVE,SIGNAL,SSID dev wifi list --rescan no | grep -m1 '^yes:'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const t = lines[0] || "none";
                root.type = t === "wifi" || t === "ethernet" ? t : "none";
                const wifi = (lines[1] || "").split(":");
                root.signal = parseInt(wifi[1]) || 0;
                root.ssid = wifi.slice(2).join(":").replace(/\\:/g, ":");
            }
        }
    }

    Process {
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: debounce.restart() }
    }

    Timer { id: debounce; interval: 300; onTriggered: root.refresh() }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
