import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Sound submenu: output device, per-app volume (like EarTrumpet), and
// microphone level / input device.
ColumnLayout {
    id: root

    required property var host
    readonly property PwNode source: Pipewire.defaultAudioSource

    spacing: 8

    // Section header (Output / Applications / Microphone): bold, so it reads
    // as a header rather than another row.
    component SectionLabel: Label {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.topMargin: 2
        font.weight: Font.Bold
    }

    component Divider: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        implicitHeight: 1
        color: Colors.outlineVariant
    }

    PageHeader {
        Layout.fillWidth: true
        title: "Sound"
        showBack: !(root.host.embedded ?? false)
        onBack: root.host.pop()
    }

    ScrollList {
        Layout.fillWidth: true
        maxHeight: 640
        spacing: 8

        // ---------- output ----------
        Tile {
            width: parent.width
            implicitHeight: outCol.implicitHeight + 12

            ColumnLayout {
                id: outCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 2

                SectionLabel { text: "Output" }

                // Volume of the current output (same as the main page slider).
                Slider {
                    id: outVol
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    Layout.bottomMargin: 4
                    readonly property PwNode sink: Pipewire.defaultAudioSink
                    readonly property bool isMuted: sink?.audio?.muted ?? false
                    PwObjectTracker { objects: [outVol.sink] }
                    muted: isMuted
                    icon: isMuted ? "volume_off" : Audio.icon(sink) === "speaker" ? "volume_up" : Audio.icon(sink)
                    value: Math.min(1, sink?.audio?.volume ?? 0)
                    onMoved: v => { if (sink?.audio) { sink.audio.volume = v; sink.audio.muted = false; } }
                    onIconClicked: if (sink?.audio) sink.audio.muted = !sink.audio.muted
                }

                Repeater {
                    model: Audio.sinks

                    ListRow {
                        required property var modelData
                        readonly property bool current: Pipewire.defaultAudioSink === modelData
                        Layout.fillWidth: true
                        icon: Audio.icon(modelData)
                        highlighted: current
                        title: Audio.shortName(modelData)
                        trailingIcon: current ? "check" : ""
                        onActivated: Pipewire.preferredDefaultAudioSink = modelData
                    }
                }
            }
        }

        // ---------- apps ----------
        Tile {
            width: parent.width
            visible: Audio.apps.length > 0
            implicitHeight: appCol.implicitHeight + 12

            ColumnLayout {
                id: appCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 4

                SectionLabel { text: "Applications" }

                Repeater {
                    model: Audio.apps

                    Item {
                        id: appRow
                        required property var modelData
                        readonly property bool muted: modelData.audio?.muted ?? false
                        Layout.fillWidth: true
                        implicitHeight: 50

                        IconImage {
                            id: appIcon
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 26
                            source: Audio.appIcon(appRow.modelData)
                            opacity: appRow.muted ? 0.5 : 1
                        }
                        Label {
                            anchors.left: appIcon.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            y: 4
                            text: Audio.appName(appRow.modelData)
                        }
                        Slider {
                            anchors.left: appIcon.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            implicitHeight: 22
                            muted: appRow.muted
                            icon: appRow.muted ? "volume_off" : "volume_up"
                            value: Math.min(1, appRow.modelData.audio?.volume ?? 0)
                            onMoved: v => { if (appRow.modelData.audio) { appRow.modelData.audio.volume = v; appRow.modelData.audio.muted = false; } }
                            onIconClicked: if (appRow.modelData.audio) appRow.modelData.audio.muted = !appRow.modelData.audio.muted
                        }
                    }
                }
            }
        }

        // ---------- microphone ----------
        Tile {
            width: parent.width
            visible: root.source !== null
            implicitHeight: micCol.implicitHeight + 12

            ColumnLayout {
                id: micCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 4

                SectionLabel { text: "Microphone" }

                Slider {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    readonly property bool isMuted: root.source?.audio?.muted ?? false
                    muted: isMuted
                    icon: isMuted ? "mic_off" : "mic"
                    value: Math.min(1, root.source?.audio?.volume ?? 0)
                    onMoved: v => { if (root.source?.audio) { root.source.audio.volume = v; root.source.audio.muted = false; } }
                    onIconClicked: if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted
                }

                Repeater {
                    model: Audio.sources.length > 1 ? Audio.sources : []

                    ListRow {
                        required property var modelData
                        readonly property bool current: Pipewire.defaultAudioSource === modelData
                        Layout.fillWidth: true
                        icon: Audio.icon(modelData)
                        highlighted: current
                        title: Audio.shortName(modelData)
                        trailingIcon: current ? "check" : ""
                        onActivated: Pipewire.preferredDefaultAudioSource = modelData
                    }
                }
            }
        }

        Tile {
            width: parent.width
            implicitHeight: 52
            ListRow {
                anchors.fill: parent
                anchors.margins: 6
                icon: "settings"
                title: "Sound Settings…"
                onActivated: { root.host.close(); Ui.launch(["kcmshell6", "kcm_pulseaudio"]); }
            }
        }
    }
}
