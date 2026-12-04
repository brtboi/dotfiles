import QtQuick
import "../components"
import "../services"

// MD3 switch.
Focusable {
    id: root

    property bool checked: false

    implicitWidth: 44
    implicitHeight: 24
    hoverLayer: false

    Rectangle {
        z: -1
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Colors.primary : Colors.surfaceContainerHighest
        border.width: root.checked ? 0 : 2
        border.color: Colors.outline
        Behavior on color { ColorAnimation { duration: 180 } }

        Rectangle {
            property real d: root.checked ? 16 : (root.pressed ? 18 : 12)
            width: d
            height: d
            radius: d / 2
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - d - 4 : 6
            color: root.checked ? Colors.primaryText : Colors.outline
            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on d { NumberAnimation { duration: 150 } }
            Behavior on color { ColorAnimation { duration: 180 } }
        }
    }
}
