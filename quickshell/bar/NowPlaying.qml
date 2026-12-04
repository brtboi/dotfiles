import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Now-playing pill (whatever's playing, Spotify preferred). Left click
// plays/pauses; right click opens a small popout with art, controls and a
// seekable progress bar; scroll skips tracks.
Pill {
    id: root

    readonly property var player: Media.player
    property string screenName
    readonly property bool open: Ui.popout === "media" && Ui.popoutOutput === screenName

    visible: player !== null
    padding: 10
    spacing: 6

    MaterialIcon {
        icon: root.player?.isPlaying ? "graphic_eq" : "music_note"
        size: 15
        fill: 1
        color: Colors.primary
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
            if (m.button === Qt.RightButton) Ui.togglePopout("media", root.screenName);
            else root.player?.togglePlaying();
        }
        onWheel: w => {
            if (!root.player) return;
            if (w.angleDelta.y < 0 && root.player.canGoNext) root.player.next();
            else if (w.angleDelta.y > 0 && root.player.canGoPrevious) root.player.previous();
        }
    }

    BarPopout {
        id: popout
        anchorItem: root
        screen: root.QsWindow.window?.screen ?? null
        open: root.open && root.player !== null
        cardWidth: 320
        onDismissed: Ui.popout = ""

        Column {
            width: parent.width
            spacing: 12

            Row {
                width: parent.width
                spacing: 12

                ClippingRectangle {
                    width: 64; height: 64
                    radius: 12
                    color: Colors.surfaceContainerHighest
                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        icon: "music_note"
                        size: 28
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
                    width: parent.width - 76
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Label { width: parent.width; text: Media.title; font.weight: Font.DemiBold; font.pixelSize: Theme.fontSize + 1; elide: Text.ElideRight }
                    Label { width: parent.width; text: Media.artist; secondary: true; visible: text !== ""; elide: Text.ElideRight }
                    Label { width: parent.width; text: root.player?.identity ?? ""; secondary: true; font.pixelSize: Theme.fontSize - 2; elide: Text.ElideRight }
                }
            }

            // Progress (click/drag to seek when the player allows it).
            Column {
                width: parent.width
                spacing: 4
                visible: Media.length > 0

                Item {
                    width: parent.width
                    height: 12
                    Rectangle {
                        id: track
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
                Item {
                    width: parent.width
                    height: 14
                    Label { text: Media.fmt(Media.position); secondary: true; font.pixelSize: Theme.fontSize - 2; font.features: ({ "tnum": 1 }) }
                    Label { anchors.right: parent.right; text: Media.fmt(Media.length); secondary: true; font.pixelSize: Theme.fontSize - 2; font.features: ({ "tnum": 1 }) }
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    size: 36; icon: "skip_previous"; fill: 1
                    opacity: root.player?.canGoPrevious ? 1 : 0.4
                    onClicked: if (root.player?.canGoPrevious) root.player.previous()
                }
                Rectangle {
                    width: 44; height: 44; radius: 22
                    color: Colors.primary
                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: root.player?.isPlaying ? "pause" : "play_arrow"
                        size: 24; fill: 1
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
                    size: 36; icon: "skip_next"; fill: 1
                    opacity: root.player?.canGoNext ? 1 : 0.4
                    onClicked: if (root.player?.canGoNext) root.player.next()
                }
            }
        }
    }
}
