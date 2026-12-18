import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Wi-Fi submenu: on/off switch, nearby networks, inline password entry.
ColumnLayout {
    id: root

    required property var host
    property string askingFor: ""        // ssid whose password row is open

    spacing: 8

    function choose(net) {
        if (net.active || Network.connecting) return;
        if (net.known || !net.secure) { Network.connect(net, ""); return; }
        if (net.enterprise) { Network.openSettings(); return; }   // needs username/cert setup
        askingFor = askingFor === net.ssid ? "" : net.ssid;
    }

    PageHeader {
        Layout.fillWidth: true
        title: "Wi-Fi"
        hasSwitch: true
        checked: Network.wifiEnabled
        showBack: !(root.host.embedded ?? false)
        onBack: root.host.pop()
        onToggled: Network.setWifiEnabled(!Network.wifiEnabled)
    }

    // One flat list (no card inside the panel).
    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: 2

        Label {
            Layout.fillWidth: true
            Layout.margins: 8
            visible: !Network.wifiEnabled || (Network.networks.length === 0)
            secondary: true
            text: !Network.wifiEnabled ? "Wi-Fi is off" : Network.scanning ? "Searching…" : "No networks found"
        }

        ScrollList {
            Layout.fillWidth: true
            visible: Network.wifiEnabled && Network.networks.length > 0
            maxHeight: 300

            Repeater {
                model: Network.networks

                Column {
                    id: entry
                    required property var modelData
                    readonly property bool asking: root.askingFor === modelData.ssid
                    width: parent.width
                    spacing: 2

                    ListRow {
                        width: parent.width
                        icon: Network.signalIcon(entry.modelData.signal)
                        iconFilled: true
                        highlighted: entry.modelData.active
                        title: entry.modelData.ssid
                        subtitle: entry.modelData.active ? "Connected"
                                : Network.connecting === entry.modelData.ssid ? "Connecting…"
                                : entry.modelData.known ? "Saved" : ""
                        trailingIcon: entry.modelData.active ? "check"
                                    : entry.modelData.secure ? "lock" : ""
                        busy: Network.connecting === entry.modelData.ssid
                        onActivated: root.choose(entry.modelData)
                    }

                    // Password entry for a new secured network.
                    Rectangle {
                        visible: entry.asking
                        width: parent.width
                        height: 38
                        radius: 12
                        color: Colors.surfaceContainerHighest
                        border.width: pw.activeFocus ? 2 : 0
                        border.color: Colors.primary

                        MaterialIcon {
                            id: key
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "key"
                            size: 16
                            color: Colors.surfaceVariantText
                        }
                        TextInput {
                            id: pw
                            readonly property bool ccFocusable: true
                            anchors.left: key.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            echoMode: TextInput.Password
                            color: Colors.surfaceText
                            selectionColor: Colors.primary
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            clip: true
                            onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                            onAccepted: {
                                Network.connect(entry.modelData, text);
                                root.askingFor = "";
                            }

                            Label {
                                anchors.fill: parent
                                visible: pw.text === ""
                                secondary: true
                                text: "Password — Enter to join"
                            }
                        }
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            visible: Network.error !== ""
            text: Network.error
            color: Colors.error
            secondary: true
            wrapMode: Text.Wrap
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

        // Connection quality (measured only while this page is open) and an
        // on-demand speed test.
        ListRow {
            Layout.fillWidth: true
            visible: Network.type !== "none"
            icon: "speed"
            busy: Network.speedPhase !== ""
            title: Network.speedPhase === "download" ? "Testing download…"
                 : Network.speedPhase === "upload" ? "Testing upload…"
                 : "Run Speed Test"
            // Before a test: link speed. After: download · upload · ping.
            subtitle: {
                if (Network.speedError) return Network.speedError;
                if (Network.speedDown < 0 && Network.speedUp < 0)
                    return "Link " + (Network.linkMbps > 0 ? Math.round(Network.linkMbps) + " Mb/s" : "…");
                const rate = v => v < 0 ? "—" : v >= 100 ? Math.round(v) + " Mb/s"
                                : v >= 1 ? v.toFixed(1) + " Mb/s" : Math.round(v * 1000) + " kb/s";
                return "↓ " + rate(Network.speedDown) + "  ·  ↑ " + rate(Network.speedUp)
                     + "  ·  " + (Network.pingMs >= 0 ? Math.round(Network.pingMs) + " ms" : "— ms");
            }
            onActivated: Network.runSpeedTest()
        }

        ListRow {
            Layout.fillWidth: true
            icon: "settings"
            title: "Wi-Fi Settings…"
            onActivated: Network.openSettings()
        }
    }

    Component.onCompleted: Network.scan()
    Binding { target: Network; property: "pageOpen"; value: root.visible }
}
