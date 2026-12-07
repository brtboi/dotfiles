import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../services"

// Frosted-glass background: a blurred snapshot of the screen behind it,
// a light tint, and an outline, clipped to a rounded rectangle.
//
// Done in QML instead of by niri so the blur is part of the shape: it can
// grow/shrink/clip with any animation at GPU speed (niri can only blur a
// whole layer surface, and resizing the surface per frame stutters).
// The snapshot is static (call capture() right before showing), so while
// the panel sits still a GlassBackdrop swaps in niri's live blur (`live`).
//
// Strength and transparency come from Theme.glass*.
ClippingRectangle {
    id: root

    required property var screen          // ShellScreen to snapshot
    property point screenPos: Qt.point(0, 0)  // our top-left on that screen
    property color tint: Theme.glassTint
    property real tintOpacity: Theme.glassOpacity
    property int blurMax: Theme.glassBlur
    property real saturation: Theme.glassSaturation
    // True while a GlassBackdrop provides live niri blur behind us: the
    // snapshot is hidden and only tint + outline are drawn.
    property bool live: false

    radius: 22
    color: "transparent"
    border.width: 1
    border.color: Qt.alpha(Colors.outlineVariant, Theme.glassOutline)

    function capture() { if (screen) shot.captureFrame(); }

    ScreencopyView {
        id: shot
        x: -root.screenPos.x
        y: -root.screenPos.y
        width: root.screen?.width ?? 0
        height: root.screen?.height ?? 0
        captureSource: root.screen
        live: false
        visible: !root.live
        paintCursor: false
        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1.0
            blurMax: root.blurMax
            saturation: root.saturation
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.tint, shot.hasContent ? root.tintOpacity : 0.9)
    }
}
