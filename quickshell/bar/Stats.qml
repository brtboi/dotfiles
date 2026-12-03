import Quickshell
import QtQuick
import "../components"
import "../services"

// Compact CPU / RAM / GPU / temp readout. Values turn tertiary when busy
// and error-colored when maxed. Click opens a system monitor.
Pill {
    id: root

    padding: 10
    spacing: 10
    interactive: true
    onClicked: Quickshell.execDetached(["plasma-systemmonitor"])

    component Stat: Row {
        id: stat
        property string icon
        property string label
        property real level: 0       // 0..100, drives the warning color
        readonly property color tint: level >= 90 ? Colors.error
                                    : level >= 70 ? Colors.tertiary
                                    : Colors.surfaceVariantText
        spacing: 3

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            icon: stat.icon
            size: 14
            fill: 1
            color: stat.level >= 70 ? stat.tint : Colors.primary
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: stat.label
            color: stat.tint
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    Stat {
        icon: "memory"
        level: SysStats.cpu
        label: Math.round(SysStats.cpu) + "%"
    }
    Stat {
        icon: "memory_alt"
        level: SysStats.ram
        label: SysStats.ramUsedGiB.toFixed(1) + "G"
    }
    Stat {
        visible: SysStats.gpu >= 0
        icon: "developer_board"
        level: SysStats.gpu
        label: Math.round(SysStats.gpu) + "%"
    }
    Stat {
        visible: SysStats.temp >= 0
        icon: "thermostat"
        level: (SysStats.temp - 30) * 100 / 65   // ~95°C → 100
        label: Math.round(SysStats.temp) + "°"
    }
}
