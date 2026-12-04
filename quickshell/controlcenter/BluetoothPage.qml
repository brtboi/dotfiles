import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Bluetooth submenu: adapter switch and paired devices (Enter connects or
// disconnects).
ColumnLayout {
    id: root

    required property var host
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: Bluetooth.devices.values
        .filter(d => d.paired || d.connected)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))

    spacing: 8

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
        onBack: root.host.pop()
        onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
    }

    Tile {
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 12

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 6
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
                onActivated: { root.host.close(); Quickshell.execDetached(["kcmshell6", "kcm_bluetooth"]); }
            }
        }
    }
}
