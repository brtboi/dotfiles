import QtQuick
import "../components"
import "../services"

// Round icon button that is filled with the accent color when `on`.
Focusable {
    id: root

    property string icon
    property bool on: false
    property real size: 34

    implicitWidth: size
    implicitHeight: size
    layerColor: on ? Colors.primaryText : Colors.surfaceText

    Rectangle {
        z: -1
        anchors.fill: parent
        radius: width / 2
        color: root.on ? Colors.primary : Colors.surfaceContainerHighest
        Behavior on color { ColorAnimation { duration: 180 } }
    }

    MaterialIcon {
        anchors.centerIn: parent
        icon: root.icon
        size: 18
        fill: root.on ? 1 : 0
        color: root.on ? Colors.primaryText : Colors.surfaceText
    }
}
