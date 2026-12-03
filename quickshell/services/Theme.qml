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
}
