import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// Invisible surface over the screen below the bar that reports a click
// anywhere (and swallows it) while `active`. Same never-resize-per-frame
// model as the panels: mapped at 1×1 and click-through while inactive,
// full size only while active.
PanelWindow {
    id: root

    property bool active: false
    signal clicked()

    visible: true
    anchors { top: true; left: true }
    margins { top: Theme.barHeight }
    implicitWidth: active ? (screen?.width ?? 1) : 1
    implicitHeight: active ? (screen?.height ?? 1) - Theme.barHeight : 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-clickcatcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: active ? null : emptyRegion
    Region { id: emptyRegion }

    MouseArea {
        anchors.fill: parent
        enabled: root.active
        acceptedButtons: Qt.AllButtons
        onPressed: root.clicked()
    }
}
