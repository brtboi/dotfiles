import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Sound submenu: pick the output device.
ColumnLayout {
    id: root

    required property var host

    spacing: 8

    PageHeader {
        Layout.fillWidth: true
        title: "Sound Output"
        onBack: root.host.pop()
    }

    Tile {
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 12

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            ScrollList {
                Layout.fillWidth: true
                maxHeight: 260

                Repeater {
                    model: Audio.sinks

                    ListRow {
                        required property var modelData
                        readonly property bool current: Pipewire.defaultAudioSink === modelData
                        width: parent.width
                        icon: Audio.icon(modelData)
                        highlighted: current
                        title: Audio.shortName(modelData)
                        trailingIcon: current ? "check" : ""
                        onActivated: Pipewire.preferredDefaultAudioSink = modelData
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
                title: "Sound Settings…"
                onActivated: { root.host.close(); Quickshell.execDetached(["kcmshell6", "kcm_pulseaudio"]); }
            }
        }
    }
}
