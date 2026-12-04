import QtQuick
import "../components"
import "../services"

// Thick MD3-style slider. The filled part never shrinks below a circle at
// its left end, and the icon sits centered in that circle (so at 0 it's a
// circle with the icon in it). Clicking the icon emits iconClicked (e.g.
// mute); dragging/clicking anywhere else sets the value.
// Keyboard: Left/Right adjust by `step`, Enter/Space = iconClicked.
Focusable {
    id: root

    property string icon
    property real value: 0          // 0..1
    property real step: 0.05
    property bool muted: false
    signal moved(real value)
    signal iconClicked()

    implicitHeight: 30
    hoverLayer: false

    function setFromX(x) { root.moved(Math.max(0, Math.min(1, x / width))); }

    Keys.onLeftPressed: e => { root.moved(Math.max(0, value - step)); e.accepted = true; }
    Keys.onRightPressed: e => { root.moved(Math.min(1, value + step)); e.accepted = true; }
    onActivated: root.iconClicked()

    Rectangle {
        id: track
        z: -1
        anchors.fill: parent
        radius: height / 2
        color: Colors.surfaceContainerHighest
        clip: true

        Rectangle {
            height: parent.height
            width: Math.max(track.height, root.value * track.width)
            radius: height / 2
            color: root.muted ? Colors.outline : Colors.primary
            Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 120 } }
            Behavior on color { ColorAnimation { duration: 180 } }
        }
    }

    MaterialIcon {
        x: (root.height - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        icon: root.icon
        size: 16
        fill: 1
        color: root.muted ? Colors.surfaceText : Colors.primaryText
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: m => { root.forceActiveFocus(); root.setFromX(m.x); }
        onPositionChanged: m => { if (pressed) root.setFromX(m.x); }
        onWheel: w => root.moved(Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? root.step : -root.step))))
    }

    // Icon hit area (above the drag area).
    MouseArea {
        width: root.height
        height: root.height
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.iconClicked(); }
    }
}
