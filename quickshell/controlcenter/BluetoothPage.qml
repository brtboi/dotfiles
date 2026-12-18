import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Bluetooth submenu: adapter switch, paired devices (Enter connects or
// disconnects), and "Pair new device": scans for a minute and lists nearby
// devices; picking one pairs, trusts and connects it. Scanning stops when
// the page closes.
ColumnLayout {
    id: root

    required property var host
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: Bluetooth.devices.values
        .filter(d => d.paired || d.connected)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))

    spacing: 8

    // ---------- pairing new devices ----------
    readonly property bool scanning: adapter?.discovering ?? false
    // Nearby, not paired, and with a name (nameless ones are mostly noise).
    readonly property var nearby: Bluetooth.devices.values
        .filter(d => !d.paired && !d.connected && (d.name || d.deviceName) && (d.name || d.deviceName) !== d.address.replace(/:/g, "-"))
        .sort((a, b) => (a.name || a.deviceName).localeCompare(b.name || b.deviceName))
    property var pairingDevice: null
    function setScan(on) {
        if (!adapter) return;
        adapter.discovering = on;
        if (on) scanTimer.restart(); else scanTimer.stop();
    }
    function pairWith(d) {
        pairingDevice = d;
        d.pair();
    }
    Timer { id: scanTimer; interval: 60000; onTriggered: root.setScan(false) }
    // Once paired: trust it (so it reconnects on its own) and connect.
    Connections {
        target: root.pairingDevice
        ignoreUnknownSignals: true
        function onPairedChanged() {
            const d = root.pairingDevice;
            if (!d?.paired) return;
            d.trusted = true;
            d.connect();
            root.pairingDevice = null;
        }
    }
    onVisibleChanged: if (!visible && scanning) setScan(false)
    Component.onDestruction: if (scanning && adapter) adapter.discovering = false

    function deviceIcon(d) {
        const i = d.icon ?? "";
        if (i.includes("headset") || i.includes("headphone")) return "headphones";
        if (i.includes("audio") || i.includes("speaker")) return "speaker";
        if (i.includes("mouse")) return "mouse";
        if (i.includes("keyboard")) return "keyboard";
        if (i.includes("phone")) return "smartphone";
        if (i.includes("gaming") || i.includes("joystick")) return "sports_esports";
        if (i.includes("computer")) return "computer";
        return "bluetooth";
    }

    PageHeader {
        Layout.fillWidth: true
        title: "Bluetooth"
        hasSwitch: true
        checked: root.adapter?.enabled ?? false
        showBack: !(root.host.embedded ?? false)
        onBack: root.host.pop()
        onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
    }

    // One flat list (no card inside the panel).
    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: 2

        Label {
            Layout.fillWidth: true
            Layout.margins: 8
            visible: !root.adapter?.enabled || root.devices.length === 0
            secondary: true
            text: !root.adapter?.enabled ? "Bluetooth is off" : "No paired devices"
        }

        ScrollList {
            Layout.fillWidth: true
            visible: (root.adapter?.enabled ?? false) && root.devices.length > 0
            maxHeight: 300

            Repeater {
                model: root.devices

                ListRow {
                    required property var modelData
                    readonly property bool busy_: modelData.state === BluetoothDeviceState.Connecting
                                                || modelData.state === BluetoothDeviceState.Disconnecting
                    width: parent.width
                    icon: root.deviceIcon(modelData)
                    highlighted: modelData.connected
                    title: modelData.name || modelData.deviceName || modelData.address
                    subtitle: busy_ ? (modelData.connected ? "Disconnecting…" : "Connecting…")
                            : modelData.connected
                                ? "Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")
                                : "Not connected"
                    busy: busy_
                    trailingIcon: modelData.connected ? "check" : ""
                    onActivated: modelData.connected ? modelData.disconnect() : modelData.connect()
                }
            }
        }

        // Pair new device: a switch-like row that starts / stops the scan,
        // then what it finds.
        ListRow {
            Layout.fillWidth: true
            visible: root.adapter?.enabled ?? false
            icon: root.scanning ? "bluetooth_searching" : "add"
            title: "Pair new device"
            subtitle: root.scanning ? (root.nearby.length ? "Searching… pick a device" : "Searching… put the device in pairing mode")
                                    : "Make sure it's in pairing mode"
            busy: root.scanning && root.nearby.length === 0
            trailingIcon: root.scanning ? "close" : ""
            onActivated: root.setScan(!root.scanning)
        }
        ScrollList {
            Layout.fillWidth: true
            visible: root.scanning && root.nearby.length > 0
            maxHeight: 240

            Repeater {
                model: root.nearby

                ListRow {
                    required property var modelData
                    readonly property bool isPairing: modelData.pairing || root.pairingDevice === modelData
                    width: parent.width
                    icon: root.deviceIcon(modelData)
                    title: modelData.name || modelData.deviceName
                    subtitle: isPairing ? "Pairing…" : "Available"
                    busy: isPairing
                    onActivated: {
                        if (isPairing) { modelData.cancelPair(); root.pairingDevice = null; }
                        else root.pairWith(modelData);
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            implicitHeight: 1
            color: Colors.outlineVariant
        }

        ListRow {
            Layout.fillWidth: true
            icon: "settings"
            title: "Bluetooth Settings…"
            onActivated: { root.host.close(); Ui.launch(["kcmshell6", "kcm_bluetooth"]); }
        }
    }
}
