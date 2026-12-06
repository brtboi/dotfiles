pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// NetworkManager state via nmcli; refreshed whenever `nmcli monitor`
// reports a change. Also scans/lists Wi-Fi networks and connects to them.
Singleton {
    id: root

    property string type: "none"     // "wifi" | "ethernet" | "none"
    property string ssid: ""
    property int signal: 0
    property bool wifiEnabled: true
    property bool airplane: false    // every radio soft-blocked via rfkill

    // [{ ssid, signal, secure, enterprise, active, known }], strongest first
    property var networks: []
    property bool scanning: false
    property string connecting: ""   // ssid being connected to
    property string error: ""        // last connection error

    // Link speed + ping, measured only while something shows them (the
    // Wi-Fi tooltip or the Wi-Fi page set these).
    property bool tipOpen: false
    property bool pageOpen: false
    readonly property bool detailsWanted: (tipOpen || pageOpen) && type !== "none"
    property real linkMbps: -1   // Wi-Fi: negotiated tx rate with the router; Ethernet: port speed
    property real pingMs: -1     // round trip to 1.1.1.1 (internet), -1 = no reply

    // Speed test on demand (Cloudflare's speed endpoints, one stream each
    // way, ~12s max per direction, up to ~75 MB of data).
    property string speedPhase: ""   // "", "download", "upload"
    property real speedDown: -1      // Mbit/s of the last test
    property real speedUp: -1
    property string speedError: ""
    function runSpeedTest() {
        if (speedTester.running) return;
        speedError = ""; speedDown = -1; speedUp = -1;
        speedPhase = "download";
        speedTester.running = true;
    }

    readonly property string icon: {
        if (type === "ethernet") return "lan";
        if (type !== "wifi") return wifiEnabled ? "wifi_find" : "wifi_off";
        return signalIcon(signal);
    }

    function signalIcon(s) {
        if (s >= 60) return "wifi";
        if (s >= 30) return "wifi_2_bar";
        return "wifi_1_bar";
    }

    // nmcli -t escapes ':' inside fields as '\:'.
    function splitTerse(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue; }
            if (c === ":") { out.push(cur); cur = ""; continue; }
            cur += c;
        }
        out.push(cur);
        return out;
    }

    function refresh() { query.running = true; }

    // Two passes: cached results right away, then a fresh scan (can take
    // ~10s when NetworkManager's cache is stale) that replaces them.
    property bool fresh: false
    function scan() {
        if (scanner.running) return;
        scanning = true;
        fresh = false;
        scanner.running = true;
    }

    // Airplane mode = rfkill soft-block of all radios (Wi-Fi + Bluetooth);
    // /dev/rfkill is user-writable through logind's seat ACL.
    function setAirplane(on) {
        airplane = on;
        Quickshell.execDetached(["sh", "-c", (on ? "rfkill block all" : "rfkill unblock all") + "; sleep 0.5"]);
        rfkillTimer.restart();
    }
    Timer { id: rfkillTimer; interval: 800; onTriggered: root.refresh() }

    function setWifiEnabled(on) {
        wifiEnabled = on;
        Quickshell.execDetached(["nmcli", "radio", "wifi", on ? "on" : "off"]);
    }

    // password is only used for networks NetworkManager doesn't know yet.
    function connect(net, password) {
        if (connector.running) return;
        error = "";
        connecting = net.ssid;
        if (net.known)
            connector.command = ["nmcli", "-w", "20", "connection", "up", "id", net.ssid];
        else if (password)
            connector.command = ["nmcli", "-w", "20", "device", "wifi", "connect", net.ssid, "password", password];
        else
            connector.command = ["nmcli", "-w", "20", "device", "wifi", "connect", net.ssid];
        connector.running = true;
    }

    function disconnect() {
        Quickshell.execDetached(["sh", "-c", "nmcli -t -f DEVICE,TYPE dev | grep ':wifi$' | cut -d: -f1 | head -1 | xargs -r nmcli dev disconnect"]);
    }

    function openSettings() {
        Ui.closeCc();
        Quickshell.execDetached(["kcmshell6", "kcm_networkmanagement"]);
    }

    Process {
        running: root.detailsWanted
        command: ["setpriv", "--pdeathsig", "TERM", "sh", Quickshell.shellDir + "/scripts/netinfo.sh"]
        stdout: SplitParser {
            onRead: line => {
                const v = parseFloat(line.slice(5));
                if (line.startsWith("link:")) root.linkMbps = isNaN(v) || v <= 0 ? -1 : v;
                else if (line.startsWith("ping:")) root.pingMs = isNaN(v) ? -1 : v;
            }
        }
        onRunningChanged: if (!running) { root.linkMbps = -1; root.pingMs = -1; }
    }

    Process {
        id: speedTester
        command: ["setpriv", "--pdeathsig", "TERM", "sh", Quickshell.shellDir + "/scripts/speedtest.sh"]
        stdout: SplitParser {
            onRead: line => {
                const [k, v] = [line.slice(0, line.indexOf(":")), line.slice(line.indexOf(":") + 1)];
                const mbps = parseFloat(v) * 8 / 1e6;
                if (k === "phase") root.speedPhase = v;
                else if (k === "down") root.speedDown = mbps > 0 ? mbps : -1;
                else if (k === "up") root.speedUp = mbps > 0 ? mbps : -1;
            }
        }
        onExited: {
            root.speedPhase = "";
            if (root.speedDown < 0 && root.speedUp < 0) root.speedError = "Speed test failed";
        }
    }

    Process {
        id: query
        command: ["sh", "-c",
            "echo \"radio:$(nmcli radio wifi)\"; " +
            "echo \"rfkill:$(rfkill -rn -o SOFT | sort -u | tr '\\n' ' ')\"; " +
            "nmcli -t -f TYPE,STATE dev | grep -m1 -E '^(ethernet|wifi):connected$' | sed 's/^/dev:/'; " +
            "nmcli -t -f ACTIVE,SIGNAL,SSID dev wifi list --rescan no | grep -m1 '^yes:' | sed 's/^/active:/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let type = "none", ssid = "", signal = 0;
                for (const line of text.split("\n")) {
                    if (line.startsWith("radio:")) root.wifiEnabled = line.slice(6).trim() === "enabled";
                    else if (line.startsWith("rfkill:")) root.airplane = line.slice(7).trim() === "blocked";
                    else if (line.startsWith("dev:")) type = line.slice(4).split(":")[0];
                    else if (line.startsWith("active:")) {
                        const f = root.splitTerse(line.slice(7));
                        signal = parseInt(f[1]) || 0;
                        ssid = f.slice(2).join(":");
                    }
                }
                root.type = type;
                root.ssid = ssid;
                root.signal = signal;
            }
        }
    }

    Process {
        id: scanner
        property bool wasFresh: false
        onRunningChanged: if (running) wasFresh = root.fresh
        onExited: if (!wasFresh && root.fresh) running = true
        command: ["sh", "-c",
            "nmcli -t -f NAME,TYPE connection show | grep ':802-11-wireless$' | sed 's/^/known:/'; " +
            "nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list --rescan \"$1\" | sed 's/^/net:/'",
            "sh", root.fresh ? "yes" : "no"]
        stdout: StdioCollector {
            onStreamFinished: {
                const known = new Set();
                const bySsid = {};
                for (const line of text.split("\n")) {
                    if (line.startsWith("known:")) {
                        known.add(root.splitTerse(line.slice(6))[0]);
                    } else if (line.startsWith("net:")) {
                        const f = root.splitTerse(line.slice(4));
                        const ssid = f.slice(3).join(":");
                        if (!ssid) continue;
                        const n = {
                            ssid,
                            signal: parseInt(f[1]) || 0,
                            secure: f[2] !== "" && f[2] !== "--",
                            enterprise: f[2].includes("802.1X"),
                            active: f[0] === "*"
                        };
                        const prev = bySsid[ssid];
                        if (!prev) bySsid[ssid] = n;
                        else {
                            prev.active = prev.active || n.active;
                            prev.signal = Math.max(prev.signal, n.signal);
                        }
                    }
                }
                root.networks = Object.values(bySsid)
                    .map(n => Object.assign(n, { known: known.has(n.ssid) }))
                    .sort((a, b) => (b.active - a.active) || (b.known - a.known) || (b.signal - a.signal));
                if (!root.fresh) {
                    root.fresh = true;          // onExited starts the fresh pass
                } else {
                    root.scanning = false;
                }
            }
        }
    }

    Process {
        id: connector
        stderr: StdioCollector { id: connectErr }
        onExited: code => {
            if (code !== 0) root.error = (connectErr.text.trim().split("\n").pop() || "Couldn't connect").replace(/^Error:\s*/, "");
            root.connecting = "";
            root.refresh();
            root.scan();
        }
    }

    Process {
        running: true
        // pdeathsig: exit with the shell instead of lingering as an orphan.
        command: ["setpriv", "--pdeathsig", "TERM", "nmcli", "monitor"]
        stdout: SplitParser { onRead: debounce.restart() }
    }

    Timer { id: debounce; interval: 300; onTriggered: root.refresh() }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
