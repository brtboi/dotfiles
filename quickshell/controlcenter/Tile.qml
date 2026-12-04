import QtQuick
import "../services"

// Rounded control-center card.
Rectangle {
    radius: 18
    color: Qt.alpha(Colors.surfaceContainerHigh, Theme.glassTileOpacity)
    border.width: 1
    border.color: Qt.alpha(Colors.outlineVariant, 0.4)
}
