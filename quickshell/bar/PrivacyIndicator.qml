import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// macOS-style privacy indicators: a bright mic / camera glyph appears only
// while something is using it. Hover lists the apps; click pins a popout
// where each app can be muted (mic) or quit.
Pill {
    id: root

    readonly property color micColor: "#ffb74d"
    readonly property color camColor: "#81c784"
    property string screenName
    readonly property bool pinned: Ui.popout === "privacy" && Ui.popoutOutput === screenName

    visible: Privacy.active || popout.shown
    padding: 9
    spacing: 4
    color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)

    MaterialIcon {
        visible: Privacy.micActive
        icon: "mic"
        fill: 1
        size: 16
        color: root.micColor
    }
    MaterialIcon {
        visible: Privacy.cameraActive
        icon: "videocam"
        fill: 1
        size: 16
        color: root.camColor
    }

    MouseArea {
        id: hover
        parent: root
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: Ui.togglePopout("privacy", root.screenName)
    }

    BarPopout {
        id: popout
        anchorItem: root
        screen: root.QsWindow.window?.screen ?? null
        open: Privacy.active && (root.pinned || hover.containsMouse)
        modal: root.pinned
        cardWidth: 300
        onDismissed: Ui.popout = ""

        Column {
            width: parent.width
            spacing: 6

            Repeater {
                model: Privacy.mic.concat(Privacy.camera)

                Item {
                    id: row
                    required property var modelData
                    readonly property bool isMic: modelData.kind === "mic"
                    readonly property bool muted: modelData.node?.audio?.muted ?? false
                    width: parent.width
                    height: 40

                    IconImage {
                        id: appIcon
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: 24
                        source: row.modelData.icon
                    }
                    Column {
                        anchors.left: appIcon.right
                        anchors.leftMargin: 10
                        anchors.right: actions.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: row.modelData.name; elide: Text.ElideRight }
                        Row {
                            spacing: 4
                            MaterialIcon {
                                icon: row.isMic ? (row.muted ? "mic_off" : "mic") : "videocam"
                                fill: 1
                                size: 13
                                color: row.isMic ? (row.muted ? Colors.surfaceVariantText : root.micColor) : root.camColor
                            }
                            Label {
                                secondary: true
                                font.pixelSize: Theme.fontSize - 2
                                text: row.isMic ? (row.muted ? "Microphone muted" : "Using microphone") : "Using camera"
                            }
                        }
                    }
                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        visible: root.pinned

                        IconButton {
                            visible: row.isMic && row.modelData.node !== null
                            size: 30
                            icon: row.muted ? "mic" : "mic_off"
                            onClicked: Privacy.toggleMute(row.modelData)
                        }
                        IconButton {
                            visible: Privacy.canQuit(row.modelData)
                            size: 30
                            icon: "close"
                            onClicked: Privacy.quit(row.modelData)
                        }
                    }
                }
            }

            Label {
                visible: !root.pinned
                width: parent.width
                secondary: true
                font.pixelSize: Theme.fontSize - 2
                text: "Click for options"
            }
        }
    }
}
