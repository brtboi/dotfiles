pragma Singleton
import Quickshell
import QtQuick

// Sizes and fonts shared by every bar component.
Singleton {
    readonly property int barHeight: 34
    readonly property int pillHeight: 26
    readonly property real pillOpacity: 0.92
    readonly property int iconSize: 16
    readonly property int gap: 6
    readonly property int edgeMargin: 8
    readonly property string font: "Inter"
    readonly property int fontSize: 12
    readonly property int subtextSize: 11

    // Frosted glass (control center, bar popouts — see components/Glass.qml).
    readonly property color glassTint: "#202124"  // dark grey over the blur
    readonly property real glassOpacity: 0.75     // ...and its opacity (0 = clear)
    readonly property int glassBlur: 44           // blur radius (px, max 64); matches niri blur passes 3 offset 3
    readonly property real glassSaturation: 0.2   // extra color in the blur
    readonly property real glassOutline: 0.55     // outline alpha
    readonly property real glassTileOpacity: 0.75 // cards/buttons inside glass panels
}
