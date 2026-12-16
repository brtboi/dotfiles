import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Now-playing pill (whatever's playing, Spotify preferred). The icon is a
// play/pause button (shows ▶ while paused); clicking anywhere else opens a
// small popout with art, controls and a seekable progress bar; scroll
// skips tracks. Faint spectrum bars (cava) bounce behind the pill, or
// behind the popout while it's open.
Pill {
    id: root

    readonly property var player: Media.player
    property string screenName
    readonly property bool open: Ui.popout === "media" && Ui.popoutOutput === screenName

    visible: player !== null
    padding: 10
    spacing: 6

    // Spectrum bars behind the title; they move to the popout while it's open.
    backdrop: AudioBars {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        maxOpacity: root.open ? 0 : 0.28
    }

    // Play/pause button.
    Item {
        id: playBtn
        z: 1
        // Pulled into the padding so the glyph's visible gap to the pill's
        // edge matches the gap after the title (measured on screen).
        Layout.leftMargin: -3.3
        implicitWidth: 22
        implicitHeight: 22
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Colors.primary
            opacity: playMouse.pressed ? 0.20 : playMouse.containsMouse ? 0.12 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        MaterialIcon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 0.5   // the glyph sits a hair high
            icon: root.player?.isPlaying ? "graphic_eq" : "play_arrow"
            size: root.player?.isPlaying ? 15 : 18
            fill: 1
            color: Colors.primary
        }
    }
    Text {
        Layout.maximumWidth: 220
        text: Media.title + (Media.artist ? "  ·  " + Media.artist : "")
        elide: Text.ElideRight
        color: Colors.surfaceText
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.weight: Font.Medium
    }

    MouseArea {
        parent: root
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (m.button === Qt.MiddleButton) root.player?.togglePlaying();
            else Ui.togglePopout("media", root.screenName);
        }
        onWheel: w => {
            if (!root.player) return;
            if (w.angleDelta.y < 0 && root.player.canGoNext) root.player.next();
            else if (w.angleDelta.y > 0 && root.player.canGoPrevious) root.player.previous();
        }
    }

    // Over the pill-wide area so the icon gets its own clicks.
    MouseArea {
        id: playMouse
        parent: root
        z: 2
        x: playBtn.x + root.padding
        y: (root.height - height) / 2
        width: playBtn.width
        height: playBtn.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.player?.togglePlaying()
    }

    BarPopout {
        id: popout
        anchorItem: root
        screen: root.QsWindow.window?.screen ?? null
        open: root.open && root.player !== null
        cardWidth: 320
        onDismissed: Ui.popout = ""

        backdrop: AudioBars {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 10
            reach: 0.75
            maxOpacity: 0.16
        }

        Column {
            width: parent.width
            spacing: 8

            Row {
                width: parent.width
                spacing: 12

                ClippingRectangle {
                    width: 52; height: 52
                    radius: 10
                    color: Colors.surfaceContainerHighest
                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        icon: "music_note"
                        size: 24
                        color: Colors.surfaceVariantText
                    }
                    Image {
                        id: art
                        anchors.fill: parent
                        source: root.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                Column {
                    width: parent.width - 64
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Label { width: parent.width; text: Media.title; font.weight: Font.DemiBold; font.pixelSize: Theme.fontSize + 1; elide: Text.ElideRight }
                    Label { width: parent.width; text: Media.artist; secondary: true; visible: text !== ""; elide: Text.ElideRight }
                }
            }

            // Progress: "1:38 ━━━━━━──── 3:55" on one line; click to seek.
            Item {
                width: parent.width
                height: 14
                visible: Media.length > 0

                Label {
                    id: posLabel
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    text: Media.fmt(Media.position)
                    secondary: true
                    font.pixelSize: Theme.fontSize - 2
                    font.features: ({ "tnum": 1 })
                }
                Item {
                    anchors.left: posLabel.right
                    anchors.right: lenLabel.left
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: 12
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Colors.surfaceContainerHighest
                        Rectangle {
                            width: parent.width * Math.min(1, Media.position / Math.max(1, Media.length))
                            height: parent.height
                            radius: 2
                            color: Colors.primary
                            Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.player?.canSeek ?? false
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: m => root.player.position = Media.length * Math.max(0, Math.min(1, m.x / width))
                    }
                }
                Label {
                    id: lenLabel
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    horizontalAlignment: Text.AlignRight
                    text: Media.fmt(Media.length)
                    secondary: true
                    font.pixelSize: Theme.fontSize - 2
                    font.features: ({ "tnum": 1 })
                }
            }

            // shuffle · prev · play/pause · next · repeat
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10

                IconButton {
                    readonly property bool on: root.player?.shuffle ?? false
                    anchors.verticalCenter: parent.verticalCenter
                    size: 30; icon: "shuffle"
                    iconColor: on ? Colors.primary : Colors.surfaceVariantText
                    visible: root.player?.shuffleSupported ?? false
                    onClicked: root.player.shuffle = !on
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    size: 32; icon: "skip_previous"; fill: 1
                    opacity: root.player?.canGoPrevious ? 1 : 0.4
                    onClicked: if (root.player?.canGoPrevious) root.player.previous()
                }
                Rectangle {
                    width: 38; height: 38; radius: 19
                    color: Colors.primary
                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: root.player?.isPlaying ? "pause" : "play_arrow"
                        size: 22; fill: 1
                        color: Colors.primaryText
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.player?.togglePlaying()
                    }
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    size: 32; icon: "skip_next"; fill: 1
                    opacity: root.player?.canGoNext ? 1 : 0.4
                    onClicked: if (root.player?.canGoNext) root.player.next()
                }
                // Off → repeat all → repeat one → off
                IconButton {
                    readonly property int st: root.player?.loopState ?? MprisLoopState.None
                    anchors.verticalCenter: parent.verticalCenter
                    size: 30
                    icon: st === MprisLoopState.Track ? "repeat_one" : "repeat"
                    iconColor: st === MprisLoopState.None ? Colors.surfaceVariantText : Colors.primary
                    visible: root.player?.loopSupported ?? false
                    onClicked: root.player.loopState =
                        st === MprisLoopState.None ? MprisLoopState.Playlist
                        : st === MprisLoopState.Playlist ? MprisLoopState.Track
                        : MprisLoopState.None
                }
            }
        }
    }
}
