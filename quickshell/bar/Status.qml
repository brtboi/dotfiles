import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import "../components"
import "../services"

// Network, bluetooth, volume, battery and the control center toggle in
// one pill. Wi-Fi / Bluetooth open their control center pages.
Pill {
    id: root

    property string screenName: ""

    padding: 4
    spacing: 2

    // Icon with an optional label and a pill-shaped hover state layer.
    component StatusItem: Item {
        id: si
        property string icon
        property string label: ""
        property color tint: Colors.surfaceText
        property real fill: 1
        signal clicked(var mouse)
        signal wheel(var wheel)

        implicitHeight: Theme.pillHeight - 6
        implicitWidth: Math.max(implicitHeight, content.implicitWidth + 14)

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: si.tint
            opacity: mouse.pressed ? 0.16 : mouse.containsMouse ? 0.10 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: 4

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: si.icon
                fill: si.fill
                color: si.tint
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: si.label !== ""
                text: si.label
                color: si.tint
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: m => si.clicked(m)
            onWheel: w => si.wheel(w)
        }
    }

    // --- network ---
    StatusItem {
        icon: Network.icon
        fill: 0
        tint: Network.type === "none" ? Colors.outline : Colors.surfaceText
        onClicked: m => {
            if (m.button === Qt.RightButton) Quickshell.execDetached(["kcmshell6", "kcm_networkmanagement"]);
            else Ui.openCc(root.screenName, "wifi");
        }
    }

    // --- bluetooth ---
    StatusItem {
        readonly property var adapter: Bluetooth.defaultAdapter
        readonly property bool connected: Bluetooth.devices.values.some(d => d.connected)
        visible: adapter !== null
        icon: !adapter?.enabled ? "bluetooth_disabled" : connected ? "bluetooth_connected" : "bluetooth"
        tint: adapter?.enabled ? Colors.surfaceText : Colors.outline
        onClicked: m => {
            if (m.button === Qt.RightButton) { if (adapter) adapter.enabled = !adapter.enabled; }
            else Ui.openCc(root.screenName, "bluetooth");
        }
    }

    // --- volume ---
    StatusItem {
        id: volume
        readonly property PwNode sink: Pipewire.defaultAudioSink
        readonly property real level: sink?.audio?.volume ?? 0
        readonly property bool muted: sink?.audio?.muted ?? true

        PwObjectTracker { objects: [volume.sink] }

        icon: muted ? "volume_off" : level < 0.5 ? "volume_down" : "volume_up"
        label: Math.round(level * 100) + "%"
        tint: muted ? Colors.outline : Colors.surfaceText
        onClicked: m => {
            if (m.button === Qt.RightButton) Ui.openCc(root.screenName, "sound");
            else if (sink?.audio) sink.audio.muted = !sink.audio.muted;
        }
        onWheel: w => {
            if (!sink?.audio) return;
            const step = w.angleDelta.y > 0 ? 0.05 : -0.05;
            sink.audio.volume = Math.max(0, Math.min(1.5, Math.round((sink.audio.volume + step) * 20) / 20));
        }
    }

    // --- battery ---
    StatusItem {
        readonly property var dev: UPower.displayDevice
        readonly property real pct: {
            const p = dev?.percentage ?? 0;
            return p <= 1 ? p * 100 : p;
        }
        readonly property bool charging: dev?.state === UPowerDeviceState.Charging

        visible: dev?.isLaptopBattery ?? false
        label: Math.round(pct) + "%"
        tint: pct <= 15 && !charging ? Colors.error : Colors.surfaceText
        icon: {
            if (charging) {
                const s = [20, 30, 50, 60, 80, 90].find(x => pct < x + 5);
                return s ? "battery_charging_" + s : "battery_charging_full";
            }
            if (pct >= 95) return "battery_full";
            return "battery_" + Math.max(0, Math.round(pct / 100 * 6)) + "_bar";
        }
        onClicked: Quickshell.execDetached(["kcmshell6", "kcm_powerdevilprofilesconfig"])
    }

    // --- control center ---
    StatusItem {
        icon: "toggle_on"
        fill: Ui.ccOpen ? 1 : 0
        tint: Ui.ccOpen ? Colors.primary : Colors.surfaceText
        onClicked: Ui.toggleCc(root.screenName)
    }
}
