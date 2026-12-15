import QtQuick
import "../services"

// Bouncing spectrum bars (services/Cava.qml) rising from the bottom edge,
// meant as a faint backdrop behind text. Fades out when there's no audio
// data (paused, or cava not installed).
Item {
    id: root

    property real gap: 2
    property real maxOpacity: 0.22
    property color color: Colors.primary
    // Tallest a bar gets, as a share of the height.
    property real reach: 0.9

    readonly property bool live: Cava.bars.length > 0
    opacity: live ? maxOpacity : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 300 } }

    Row {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.gap
        Repeater {
            model: Cava.count
            Rectangle {
                required property int index
                readonly property real w: (root.width - root.gap * (Cava.count - 1)) / Cava.count
                anchors.bottom: parent.bottom
                width: Math.max(1, w)
                // Square root: cava's levels mostly sit around 0.1-0.3,
                // which would leave the bars barely off the floor.
                height: Math.max(2, root.height * root.reach * Math.min(1, Math.sqrt(Cava.bars[index] ?? 0) * 1.1))
                radius: Math.min(width / 2, 2)
                color: root.color
                Behavior on height { NumberAnimation { duration: 60 } }
            }
        }
    }
}
