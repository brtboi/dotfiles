import QtQuick
import "../components"
import "../services"

// niri workspaces on one output. Inactive workspaces are grey dots; a
// single primary indicator slides to the
// active one, its leading edge moving first so it stretches like an MD3
// tab indicator.
Pill {
    id: root

    property string output: ""
    readonly property var list: Niri.workspacesOn(output)
    readonly property int activeIndex: list.findIndex(w => w.is_active)

    readonly property int dot: 8
    readonly property int activeWidth: 22
    readonly property int gap: 5

    padding: 9
    visible: list.length > 0
    interactive: true
    onWheel: w => Niri.focusWorkspaceRelative(w.angleDelta.y < 0 ? 1 : -1)

    Item {
        implicitWidth: Math.max(0, root.list.length * (root.dot + root.gap) - root.gap)
                       + (root.activeIndex >= 0 ? root.activeWidth - root.dot : 0)
        implicitHeight: root.dot

        Row {
            spacing: root.gap

            Repeater {
                // An integer model keeps delegates alive across niri updates
                // (the list itself is a fresh array each event), so the
                // width/opacity Behaviors actually animate.
                model: root.list.length

                Rectangle {
                    id: ws
                    required property int index
                    readonly property var info: root.list[index] ?? ({})
                    readonly property bool active: index === root.activeIndex

                    width: active ? root.activeWidth : root.dot
                    height: root.dot
                    radius: root.dot / 2
                    color: Colors.outline
                    opacity: active ? 0 : 1

                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Niri.focusWorkspace(ws.info)
                    }
                }
            }
        }

        // Sliding indicator. Its edges animate separately: the edge leading
        // in the direction of travel is fast, the trailing one lags, so the
        // pill stretches toward the target and then catches up.
        Rectangle {
            id: indicator
            visible: root.activeIndex >= 0

            readonly property real targetLeft: Math.max(0, root.activeIndex) * (root.dot + root.gap)
            property bool movingRight: true
            property real edgeL: targetLeft
            property real edgeR: targetLeft + root.activeWidth

            onTargetLeftChanged: {
                movingRight = targetLeft > edgeL;
                edgeL = targetLeft;
                edgeR = targetLeft + root.activeWidth;
            }

            Behavior on edgeL { NumberAnimation { duration: indicator.movingRight ? 380 : 180; easing.type: Easing.OutCubic } }
            Behavior on edgeR { NumberAnimation { duration: indicator.movingRight ? 180 : 380; easing.type: Easing.OutCubic } }

            x: edgeL
            width: edgeR - edgeL
            height: root.dot
            radius: root.dot / 2
            color: Colors.primary
        }
    }
}
