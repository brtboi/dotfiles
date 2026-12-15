import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../services"

// Rounded container for a group of bar items.
Rectangle {
    id: root

    default property alias content: row.data
    // Drawn behind the content, clipped to the pill's shape.
    property alias backdrop: backdropItem.data
    property real padding: 10
    property alias spacing: row.spacing
    property bool interactive: false
    property bool animateWidth: true

    signal clicked(var mouse)
    signal wheel(var wheel)

    implicitHeight: Theme.pillHeight
    implicitWidth: row.implicitWidth + padding * 2
    radius: height / 2
    color: Qt.alpha(Colors.surfaceContainer, Theme.pillOpacity)
    border.width: 1
    border.color: Qt.alpha(Colors.outlineVariant, 0.5)

    Behavior on implicitWidth {
        enabled: root.animateWidth
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: m => root.clicked(m)
        onWheel: w => root.wheel(w)
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        Item { id: backdropItem; anchors.fill: parent }
    }

    RowLayout {
        id: row
        // Left-anchored so content never re-centers while the pill resizes.
        anchors.left: parent.left
        anchors.leftMargin: root.padding
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
