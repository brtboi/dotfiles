pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Paired KDE Connect devices via kdeconnect-cli (+ battery over D-Bus).
// Polled lightly; faster while the control center is open.
Singleton {
    id: root

    readonly property bool available: devices.length > 0
    // [{ id, name, reachable, battery (-1 unknown), charging }]
    property var devices: []
    readonly property var reachable: devices.filter(d => d.reachable)

    function refresh() { if (!query.running) query.running = true; }

    function run(id, args) {
        Quickshell.execDetached(["kdeconnect-cli", "-d", id].concat(args));
    }
    function ring(id) { run(id, ["--ring"]); }
    function ping(id) { run(id, ["--ping"]); }
    function sendClipboard(id) { run(id, ["--send-clipboard"]); }
    function lockDevice(id) { run(id, ["--lock"]); }
    function shareFile(id) {
        Ui.closeCc();
        Quickshell.execDetached(["sh", "-c",
            'f=$(kdialog --title "Send to phone" --getopenfilename "$HOME") && [ -n "$f" ] && kdeconnect-cli -d "$1" --share "$f"',
            "sh", id]);
    }

    Process {
        id: query
        command: ["sh", "-c", `
            command -v kdeconnect-cli >/dev/null || exit 0
            kdeconnect-cli -l 2>/dev/null | sed -n 's/^- \\(.*\\): \\([0-9a-f_]*\\).*(\\(.*\\))$/\\2\\t\\1\\t\\3/p' |
            while IFS="$(printf '\\t')" read -r id name state; do
                bat=-1; chg=false
                case "$state" in *reachable*)
                    p=/modules/kdeconnect/devices/$id/battery
                    bat=$(busctl --user get-property org.kde.kdeconnect $p org.kde.kdeconnect.device.battery charge 2>/dev/null | cut -d' ' -f2)
                    chg=$(busctl --user get-property org.kde.kdeconnect $p org.kde.kdeconnect.device.battery isCharging 2>/dev/null | cut -d' ' -f2)
                esac
                printf '%s\\t%s\\t%s\\t%s\\t%s\\n' "$id" "$name" "$state" "\${bat:--1}" "\${chg:-false}"
            done`]
        stdout: StdioCollector {
            onStreamFinished: {
                root.devices = text.split("\n").filter(l => l.trim()).map(l => {
                    const [id, name, state, bat, chg] = l.split("\t");
                    return { id, name, reachable: state.includes("reachable"), battery: Number(bat), charging: chg === "true" };
                }).sort((a, b) => b.reachable - a.reachable);
            }
        }
    }

    Timer {
        interval: Ui.ccOpen ? 5000 : 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Connections {
        target: Ui
        function onCcOpenChanged() { if (Ui.ccOpen) root.refresh(); }
    }
}
