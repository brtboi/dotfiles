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
    readonly property real glassOpacity: 0.0      // tint over the blur (0 = clear)
    readonly property int glassBlur: 64           // blur radius (px, max 64)
    readonly property real glassSaturation: 0.2   // extra color in the blur
    readonly property real glassDim: 0.4          // darkens the blur so light text stays
                                                  // readable over white pages (0 = off)
    readonly property real glassOutline: 0.55     // outline alpha
    readonly property real glassTileOpacity: 0.38 // cards inside glass panels
}
