import QtQuick
import "../services"

// Circular icon button with a Material state layer (hover / press tint).
Item {
    id: root

    property alias icon: glyph.icon
    property alias iconColor: glyph.color
    property alias fill: glyph.fill
    property real size: Theme.pillHeight - 6

    signal clicked(var mouse)
    signal wheel(var wheel)

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: glyph.color
        opacity: mouse.pressed ? 0.16 : mouse.containsMouse ? 0.10 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    MaterialIcon {
        id: glyph
        anchors.centerIn: parent
        size: Theme.iconSize
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => root.clicked(m)
        onWheel: w => root.wheel(w)
    }
}
