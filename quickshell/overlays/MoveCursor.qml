import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// While Mod+Alt+CapsLock is held (moving columns with the nav keys), the
// pointer turns into a left-right move cursor.
//
// Wayland only lets the surface under the pointer pick the cursor, so while
// the combo is held each screen gets an invisible full-screen surface whose
// only job is its cursor shape. It takes no keyboard focus, so the keys still
// reach niri. Otherwise it's a 1x1 click-through surface (never re-created).
// Held-key state comes from keyd (services/KeyLayers.qml).
Variants {
    model: Quickshell.screens

    PanelWindow {
        required property var modelData
        readonly property bool on: KeyLayers.moving

        screen: modelData
        anchors { top: true; left: true }
        implicitWidth: on ? modelData.width : 1
        implicitHeight: on ? modelData.height : 1
        mask: on ? null : none
        Region { id: none }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-cursor"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            cursorShape: Qt.SizeHorCursor
        }
    }
}
