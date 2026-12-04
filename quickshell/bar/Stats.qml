import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Compact CPU / RAM / GPU / temp readout. Values turn tertiary when busy
// and error-colored when maxed. Click (left or right) opens a glass popout
// with meters and the apps using the most CPU / memory, each of which can
// be ended; middle click opens Plasma System Monitor.
Pill {
    id: root

    property string screenName
    readonly property bool open: Ui.popout === "stats" && Ui.popoutOutput === screenName

    padding: 10
    spacing: 10

    MouseArea {
        parent: root
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (m.button === Qt.MiddleButton) Quickshell.execDetached(["plasma-systemmonitor"]);
            else Ui.togglePopout("stats", root.screenName);
        }
    }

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

    // ---------------- popout ----------------

    property string sortBy: "cpu"          // "cpu" | "mem"
    property var groups: ({ cpu: [], mem: [] })
    readonly property var rows: groups[sortBy] ?? []

    // Sampler runs only while the popout is open.
    Process {
        running: root.open
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellDir + "/scripts/procs.py"]
        stdout: SplitParser {
            onRead: line => { try { root.groups = JSON.parse(line); } catch (e) {} }
        }
        onRunningChanged: if (!running) root.groups = ({ cpu: [], mem: [] })
    }

    function appEntry(g) {
        return DesktopEntries.heuristicLookup(g.flatpak || g.name);
    }
    function fmtMem(b) {
        return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.round(b / 1048576) + " MB";
    }
    function endGroup(g) {
        if (!g.own) return;
        Quickshell.execDetached(["kill", "-TERM"].concat(g.pids.map(String)));
    }

    component Meter: Column {
        id: meter
        property string icon
        property string title
        property string value
        property real level: 0          // 0..100
        Layout.fillWidth: true
        spacing: 5

        Row {
            width: parent.width
            spacing: 5
            MaterialIcon { anchors.verticalCenter: parent.verticalCenter; icon: meter.icon; size: 15; fill: 1; color: Colors.primary }
            Label { anchors.verticalCenter: parent.verticalCenter; text: meter.title; secondary: true }
        }
        Label { text: meter.value; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
        Rectangle {
            width: parent.width
            height: 4
            radius: 2
            color: Qt.alpha(Colors.surfaceContainerHighest, Theme.glassTileOpacity)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, meter.level / 100))
                height: parent.height
                radius: 2
                color: meter.level >= 90 ? Colors.error : meter.level >= 70 ? Colors.tertiary : Colors.primary
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }
    }

    BarPopout {
        anchorItem: root
        screen: root.QsWindow.window?.screen ?? null
        open: root.open
        cardWidth: 340
        onDismissed: Ui.popout = ""

        Column {
            width: parent.width
            spacing: 12

            RowLayout {
                width: parent.width
                spacing: 12
                Meter { icon: "memory"; title: "CPU"; value: Math.round(SysStats.cpu) + "%"; level: SysStats.cpu }
                Meter { icon: "memory_alt"; title: "Memory"; value: SysStats.ramUsedGiB.toFixed(1) + " GB"; level: SysStats.ram }
                Meter { visible: SysStats.gpu >= 0; icon: "developer_board"; title: "GPU"; value: Math.round(SysStats.gpu) + "%"; level: SysStats.gpu }
                Meter { visible: SysStats.temp >= 0; icon: "thermostat"; title: "Temp"; value: Math.round(SysStats.temp) + "°C"; level: (SysStats.temp - 30) * 100 / 65 }
            }

            // Sort: CPU | Memory
            Row {
                spacing: 6
                Repeater {
                    model: [{ key: "cpu", label: "CPU" }, { key: "mem", label: "Memory" }]
                    Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool active: root.sortBy === modelData.key
                        width: chipLabel.implicitWidth + 24
                        height: 26
                        radius: 13
                        color: active ? Colors.secondaryContainer : Qt.alpha(Colors.surfaceContainerHighest, Theme.glassTileOpacity)
                        Behavior on color { ColorAnimation { duration: 180 } }
                        Label {
                            id: chipLabel
                            anchors.centerIn: parent
                            text: chip.modelData.label
                            color: chip.active ? Colors.secondaryContainerText : Colors.surfaceText
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sortBy = chip.modelData.key
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 2

                Label {
                    visible: root.rows.length === 0
                    secondary: true
                    text: "Measuring…"
                    height: 36
                }

                Repeater {
                    model: root.rows.length

                    Item {
                        id: prow
                        required property int index
                        readonly property var g: root.rows[index] ?? ({ name: "", pids: [], cpu: 0, mem: 0, own: false })
                        readonly property var entry: root.appEntry(g)
                        width: parent.width
                        height: 36

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: Colors.surfaceText
                            opacity: rowMouse.containsMouse ? 0.08 : 0
                            Behavior on opacity { NumberAnimation { duration: 110 } }
                        }
                        MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true }

                        IconImage {
                            id: picon
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 20
                            source: Quickshell.iconPath(prow.entry?.icon || prow.g.name, "application-x-executable")
                        }
                        Label {
                            anchors.left: picon.right
                            anchors.leftMargin: 10
                            anchors.right: pval.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: (prow.entry?.name || prow.g.name) + (prow.g.pids.length > 1 ? "  ·  " + prow.g.pids.length : "")
                        }
                        Label {
                            id: pval
                            anchors.right: kill.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            secondary: true
                            font.features: ({ "tnum": 1 })
                            text: root.sortBy === "cpu" ? prow.g.cpu.toFixed(1) + "%" : root.fmtMem(prow.g.mem)
                        }
                        IconButton {
                            id: kill
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            size: 28
                            icon: "close"
                            iconColor: Colors.error
                            visible: prow.g.own
                            opacity: rowMouse.containsMouse ? 1 : 0.35
                            onClicked: root.endGroup(prow.g)
                        }
                    }
                }
            }
        }
    }
}
