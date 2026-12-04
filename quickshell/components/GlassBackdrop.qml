import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// Live background blur for a glass panel while it sits still.
//
// Glass (QML) blurs a snapshot, which can follow any animation but goes
// stale; niri's blur is live but can only cover a whole surface. So while
// a panel is open and not animating, this click-through surface on the Top
// layer (under our Overlay panels) covers exactly the panel and niri blurs
// what's behind it — layer-rule for namespace "quickshell-glass-<radius>"
// in niri/config.kdl. The panel hides its snapshot meanwhile (Glass.live).
// Inactive, it shrinks to a 1x1 surface (kept mapped so it's instant).
PanelWindow {
    id: root

    property bool active: false
    property rect area: Qt.rect(0, 0, 1, 1)   // on-screen rect, logical px
    property int radius: 26

    visible: true
    anchors { top: true; left: true }
    margins { top: active ? Math.round(area.y) : 0; left: active ? Math.round(area.x) : 0 }
    implicitWidth: active ? Math.max(1, Math.round(area.width)) : 1
    implicitHeight: active ? Math.max(1, Math.round(area.height)) : 1
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-glass-" + radius
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
}
