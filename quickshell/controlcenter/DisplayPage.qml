import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Displays submenu: every output niri knows about, with an on/off switch
// and scale chips. Changes apply live via `niri msg output` (not saved to
// config.kdl). The last enabled display can't be turned off.
ColumnLayout {
    id: root

    required property var host
    property var outputs: []       // [{ name, model, on, mode, scale, internal }]
    readonly property int enabledCount: outputs.filter(o => o.on).length
    readonly property var scales: [1, 1.25, 1.5, 1.75, 2]

    spacing: 8

    function refresh() { query.running = true; }
    function apply(args) {
        setter.command = ["niri", "msg", "output"].concat(args);
        setter.running = true;
    }

    Process {
        id: query
        running: true
        command: ["niri", "msg", "-j", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text);
                    root.outputs = Object.values(o).map(x => {
                        const m = x.current_mode !== null ? x.modes[x.current_mode] : null;
                        return {
                            name: x.name,
                            model: [x.make, x.model].filter(v => v && v !== "Unknown").join(" ") || x.name,
                            on: x.logical !== null,
                            mode: m ? m.width + "×" + m.height + " @ " + Math.round(m.refresh_rate / 1000) + " Hz" : "",
                            scale: x.logical?.scale ?? 1,
                            internal: x.name.startsWith("eDP")
                        };
                    }).sort((a, b) => b.internal - a.internal || a.name.localeCompare(b.name));
                } catch (e) { console.warn("outputs: " + e); }
            }
        }
    }
    Process { id: setter; onExited: root.refresh() }

    PageHeader {
        Layout.fillWidth: true
        title: "Displays"
        onBack: root.host.pop()
    }

    Repeater {
        model: root.outputs

        Tile {
            id: card
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: cardBody.implicitHeight + 20

            Column {
                id: cardBody
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 10

                Item {
                    width: parent.width
                    height: 34

                    Rectangle {
                        id: badge
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34; height: 34; radius: 17
                        color: card.modelData.on ? Colors.primary : Colors.surfaceContainerHighest
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: card.modelData.internal ? "laptop" : "desktop_windows"
                            size: 18
                            fill: 1
                            color: card.modelData.on ? Colors.primaryText : Colors.surfaceText
                        }
                    }
                    Column {
                        anchors.left: badge.right
                        anchors.leftMargin: 10
                        anchors.right: sw.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: card.modelData.internal ? "Built-in Display" : card.modelData.model }
                        Label { width: parent.width; secondary: true; text: card.modelData.on ? card.modelData.mode : "Off" }
                    }
                    Switch {
                        id: sw
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        checked: card.modelData.on
                        enabled: !(card.modelData.on && root.enabledCount <= 1)
                        opacity: enabled ? 1 : 0.5
                        onActivated: root.apply([card.modelData.name, card.modelData.on ? "off" : "on"])
                    }
                }

                // Scale chips
                Row {
                    visible: card.modelData.on
                    spacing: 6
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Scale"; secondary: true; width: 42 }
                    Repeater {
                        model: root.scales
                        Focusable {
                            id: chip
                            required property var modelData
                            readonly property bool active: Math.abs(card.modelData.scale - modelData) < 0.01
                            width: 46; height: 26
                            layerColor: active ? Colors.secondaryContainerText : Colors.surfaceText
                            onActivated: root.apply([card.modelData.name, "scale", String(modelData)])
                            Rectangle {
                                z: -1
                                anchors.fill: parent
                                radius: height / 2
                                color: chip.active ? Colors.secondaryContainer : Colors.surfaceContainerHighest
                            }
                            Label {
                                anchors.centerIn: parent
                                text: chip.modelData + "×"
                                font.pixelSize: Theme.fontSize - 1
                                color: chip.active ? Colors.secondaryContainerText : Colors.surfaceText
                            }
                        }
                    }
                }
            }
        }
    }

    Label {
        Layout.fillWidth: true
        Layout.leftMargin: 6
        secondary: true
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontSize - 2
        text: "Changes last until you log out. Make them permanent in niri/config.kdl."
    }
}
