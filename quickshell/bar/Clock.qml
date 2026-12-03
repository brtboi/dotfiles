import Quickshell
import QtQuick
import "../components"
import "../services"

Pill {
    padding: 12
    spacing: 8

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Text {
        text: Qt.formatDateTime(clock.date, "ddd, MMM d")
        color: Colors.surfaceVariantText
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.weight: Font.Medium
    }

    Text {
        text: Qt.formatDateTime(clock.date, "HH:mm")
        color: Colors.primary
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 1
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })
    }
}
