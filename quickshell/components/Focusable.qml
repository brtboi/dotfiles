import QtQuick
import "../services"

// Base for everything in the control center that can be focused with the
// arrow keys and activated with Enter/Space or a click. The control center
// finds these by the `ccFocusable` flag and moves focus between them
// spatially. A focus ring shows only once the keyboard has been used.
Item {
    id: f

    readonly property bool ccFocusable: true
    property bool ccDefault: false            // focused first when its page opens
    property real radius: height / 2
    property bool hoverLayer: true            // draw an MD state layer on hover/press
    property color layerColor: Colors.surfaceText
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    signal activated()

    activeFocusOnTab: true

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
            f.activated();
            e.accepted = true;
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            f.forceActiveFocus();
            f.activated();
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: f.radius
        color: f.layerColor
        visible: f.hoverLayer
        opacity: f.pressed ? 0.14 : f.hovered ? 0.08 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    Rectangle {
        z: 100
        anchors.fill: parent
        anchors.margins: -3
        radius: f.radius + 3
        color: "transparent"
        border.width: 2
        border.color: Colors.primary
        opacity: f.activeFocus && CcNav.keyboard ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
}
