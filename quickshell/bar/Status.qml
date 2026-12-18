import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import "../components"
import "../services"

// Network, bluetooth, volume, battery and the control center toggle in
// one pill. Left click opens the matching control center page (again:
// closes it); right click is the quick toggle (Wi-Fi on/off, Bluetooth
// on/off, mute, cycle power mode).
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
        // Widest label it can show (e.g. "↓999K ↑999K"); the label keeps this
        // width so a changing number doesn't make the pill jitter.
        property string labelTemplate: ""
        // Hover tooltip: { title, lines: [...] }, or null for none.
        property var tip: null
        readonly property bool hovered: mouse.containsMouse
        onHoveredChanged: root.hoverChanged(si, hovered)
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
                id: glyph
                anchors.verticalCenter: parent.verticalCenter
                icon: si.icon
                fill: si.fill
                color: si.tint
            }
            TextMetrics { id: widest; font: lbl.font; text: si.labelTemplate }
            Text {
                id: lbl
                anchors.verticalCenter: parent.verticalCenter
                visible: si.label !== ""
                width: Math.max(implicitWidth, si.labelTemplate !== "" ? Math.ceil(widest.advanceWidth) : 0)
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
            onClicked: m => { root.hideTip(); si.clicked(m); }
            onWheel: w => si.wheel(w)
        }
    }

    // --- network ---
    StatusItem {
        icon: Network.icon
        fill: 0
        tint: Network.type === "none" ? Colors.outline : Colors.surfaceText
        id: netItem
        tip: ({
            title: Network.type === "wifi" ? Network.ssid
                 : Network.type === "ethernet" ? "Ethernet"
                 : Network.wifiEnabled ? "Not connected" : "Wi-Fi off",
            lines: Network.type === "none" ? [] : [
                ...(Network.type === "wifi" ? ["Signal " + Network.signal + "%"] : []),
                "Link " + (Network.linkMbps > 0 ? Math.round(Network.linkMbps) + " Mbit/s" : "…")
                    + "  ·  Ping " + (Network.pingMs >= 0 ? Math.round(Network.pingMs) + " ms" : Network.linkMbps > 0 ? "—" : "…"),
                "Now ↓ " + root.fmtSpeed(SysStats.netDown) + "  ·  ↑ " + root.fmtSpeed(SysStats.netUp)
            ]
        })
        onClicked: m => {
            if (m.button === Qt.LeftButton) Ui.toggleCcPage(root.screenName, "wifi");
            else if (m.button === Qt.RightButton) Network.setWifiEnabled(!Network.wifiEnabled);
        }
    }

    // --- bluetooth ---
    StatusItem {
        readonly property var adapter: Bluetooth.defaultAdapter
        readonly property bool connected: Bluetooth.devices.values.some(d => d.connected)
        visible: adapter !== null
        icon: !adapter?.enabled ? "bluetooth_disabled" : connected ? "bluetooth_connected" : "bluetooth"
        tip: {
            if (!adapter?.enabled) return { title: "Bluetooth off", lines: [] };
            const devs = Bluetooth.devices.values.filter(d => d.connected)
                .map(d => (d.name || d.deviceName || d.address) + (d.batteryAvailable ? "  ·  " + Math.round(d.battery * 100) + "%" : ""));
            return { title: "Bluetooth", lines: devs.length ? devs : ["No devices connected"] };
        }
        tint: adapter?.enabled ? Colors.surfaceText : Colors.outline
        onClicked: m => {
            if (m.button === Qt.LeftButton) Ui.toggleCcPage(root.screenName, "bluetooth");
            else if (m.button === Qt.RightButton && adapter) adapter.enabled = !adapter.enabled;
        }
    }

    // --- volume ---
    StatusItem {
        id: volume
        readonly property PwNode sink: Pipewire.defaultAudioSink
        readonly property real level: sink?.audio?.volume ?? 0
        readonly property bool muted: sink?.audio?.muted ?? true

        PwObjectTracker { objects: [volume.sink] }

        // Headphones/earbuds/headset show as themselves; speakers by level.
        readonly property string device: Audio.icon(sink)
        icon: muted ? "volume_off"
            : ["headphones", "earbuds", "headset_mic"].includes(device) ? device
            : level < 0.5 ? "volume_down" : "volume_up"
        label: Math.round(level * 100) + "%"
        tint: muted ? Colors.outline : Colors.surfaceText
        tip: ({ title: sink ? Audio.shortName(sink) : "No output", lines: [muted ? "Muted" : "Volume " + Math.round(level * 100) + "%"] })
        onClicked: m => {
            if (m.button === Qt.LeftButton) Ui.toggleCcPage(root.screenName, "sound");
            else if (m.button === Qt.RightButton && sink?.audio) sink.audio.muted = !sink.audio.muted;
        }
        onWheel: w => {
            if (!sink?.audio) return;
            const step = w.angleDelta.y > 0 ? 0.05 : -0.05;
            sink.audio.volume = Math.max(0, Math.min(1.5, Math.round((sink.audio.volume + step) * 20) / 20));
        }
    }

    // --- battery (left click: power page; right click cycles power mode, briefly showing it) ---
    StatusItem {
        id: battery
        readonly property var dev: UPower.displayDevice
        readonly property var modes: [
            { profile: PowerProfile.PowerSaver, icon: "energy_savings_leaf", label: "Saver" },
            { profile: PowerProfile.Balanced, icon: "balance", label: "Balanced" },
            { profile: PowerProfile.Performance, icon: "bolt", label: "Performance" }
        ].filter(o => o.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
        readonly property var mode: modes.find(o => o.profile === PowerProfiles.profile) ?? null
        property bool showMode: false
        Timer { id: modeTimer; interval: 1600; onTriggered: battery.showMode = false }
        readonly property real pct: {
            const p = dev?.percentage ?? 0;
            return p <= 1 ? p * 100 : p;
        }
        readonly property bool charging: dev?.state === UPowerDeviceState.Charging

        visible: dev?.isLaptopBattery ?? false
        tip: {
            const secs = charging ? (dev?.timeToFull ?? 0) : (dev?.timeToEmpty ?? 0);
            const t = secs > 0 ? (secs >= 3600 ? Math.floor(secs / 3600) + " h " : "") + Math.round(secs % 3600 / 60) + " min" : "";
            return {
                title: (mode ? mode.label : "Balanced") + " mode",
                lines: [Math.round(pct) + "%" + (charging ? "  ·  charging" : "")
                        + (t ? (charging ? ", full in " : "  ·  ") + t + (charging ? "" : " left") : "")]
            };
        }
        label: showMode && mode ? mode.label : Math.round(pct) + "%"
        tint: pct <= 15 && !charging ? Colors.error : Colors.surfaceText
        icon: {
            if (showMode && mode) return mode.icon;
            if (charging) {
                const s = [20, 30, 50, 60, 80, 90].find(x => pct < x + 5);
                return s ? "battery_charging_" + s : "battery_charging_full";
            }
            if (pct >= 95) return "battery_full";
            return "battery_" + Math.max(0, Math.round(pct / 100 * 6)) + "_bar";
        }
        onClicked: m => {
            if (m.button === Qt.LeftButton) { Ui.toggleCcPage(root.screenName, "power"); return; }
            if (m.button !== Qt.RightButton) return;
            const i = modes.findIndex(o => o.profile === PowerProfiles.profile);
            PowerProfiles.profile = modes[(i + 1) % modes.length].profile;
            showMode = true;
            modeTimer.restart();
        }
    }

    // --- hover tooltip ---
    // Shows after a short hover; moving to a neighbouring icon slides it
    // over right away. Hidden on click and while a panel is open.
    property Item hoverTarget: null
    property Item tipItem: null
    function hoverChanged(item, on) {
        if (on) {
            hoverTarget = item;
            if (tipItem) { tipItem = item; hideTimer.stop(); }
            else showTimer.restart();
        } else if (hoverTarget === item) {
            hoverTarget = null;
            showTimer.stop();
            hideTimer.restart();
        }
    }
    // Link speed / ping are only measured while the Wi-Fi tooltip is up.
    Binding { target: Network; property: "tipOpen"; value: root.tipItem === netItem }
    function hideTip() { showTimer.stop(); tipItem = null; }
    Timer { id: showTimer; interval: 450; onTriggered: root.tipItem = root.hoverTarget }
    Timer { id: hideTimer; interval: 120; onTriggered: if (!root.hoverTarget) root.tipItem = null }

    function fmtSpeed(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s";
        return Math.round(b / 1024) + " KB/s";
    }

    BarPopout {
        anchorItem: root.tipItem ?? root
        screen: root.QsWindow.window?.screen ?? null
        open: root.tipItem !== null && root.tipItem.tip !== null && !Ui.ccOpen && Ui.popout === ""
        modal: false
        cardWidth: 230
        padding: 12

        Column {
            width: parent.width
            spacing: 3
            Label {
                width: parent.width
                text: root.tipItem?.tip?.title ?? ""
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Repeater {
                model: root.tipItem?.tip?.lines ?? []
                Label {
                    required property string modelData
                    width: parent.width
                    text: modelData
                    secondary: true
                    elide: Text.ElideRight
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }

    // --- control center ---
    // Control center toggle: a little drawn switch whose knob slides
    // right (and fills in) while the control center is open.
    Item {
        id: ccToggle
        implicitHeight: Theme.pillHeight - 6
        implicitWidth: implicitHeight + 8
        readonly property real t: Ui.ccOpen ? 1 : 0
        property real pos: t
        Behavior on pos { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        readonly property color tint: Ui.ccOpen ? Colors.primary : Colors.surfaceText

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: ccToggle.tint
            opacity: ccMouse.pressed ? 0.16 : ccMouse.containsMouse ? 0.10 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Rectangle {
            id: track
            anchors.centerIn: parent
            width: 20
            height: 12
            radius: 6
            color: Qt.alpha(Colors.primary, ccToggle.pos)
            border.width: 1.5
            border.color: Qt.tint(Colors.surfaceText, Qt.alpha(Colors.primary, ccToggle.pos))

            // Constant size and a whole-pixel y, so the knob only moves
            // sideways (a size change re-rounds its vertical position).
            Rectangle {
                width: 6
                height: 6
                radius: 3
                y: Math.round((parent.height - height) / 2)
                x: 3 + (parent.width - width - 6) * ccToggle.pos
                color: Qt.tint(Colors.surfaceText, Qt.alpha(Colors.primaryText, ccToggle.pos))
            }
        }

        MouseArea {
            id: ccMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: Ui.toggleCc(root.screenName)
        }
    }
}
