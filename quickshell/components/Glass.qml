import QtQuick
import "../services"

// The visible part of a glass panel: a faint tint and an outline, rounded.
// The blur itself is niri's: the panel's window asks niri to blur behind
// exactly this area with BackgroundEffect.blurRegion (see DESIGN.md), so
// it stays live and follows every animation.
//
// Tint strength and outline come from Theme.glass*.
Rectangle {
    property color tint: Theme.glassTint
    property real tintOpacity: Theme.glassOpacity

    radius: 22
    color: Qt.alpha(tint, tintOpacity)
    border.width: 1
    border.color: Qt.alpha(Colors.outlineVariant, Theme.glassOutline)
}
