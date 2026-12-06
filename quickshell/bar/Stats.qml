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

    // Rows = the top apps by CPU plus the top by memory, refreshed every
    // 2s while the popout is open. Click a column header to sort by it;
    // click again to flip the direction.
    property string sortBy: "cpu"          // "cpu" | "mem"
    property bool sortDesc: true
    property var groups: []
    readonly property var rows: groups.slice().sort((a, b) => {
        const d = sortBy === "cpu" ? (a.cpu - b.cpu) || (a.mem - b.mem) : (a.mem - b.mem) || (a.cpu - b.cpu);
        return sortDesc ? -d : d;
    })
    function sortOn(key) {
        if (sortBy === key) sortDesc = !sortDesc;
        else { sortBy = key; sortDesc = true; }
    }

    // Sampler runs only while the popout is open.
    Process {
        running: root.open
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellDir + "/scripts/procs.py"]
        stdout: SplitParser {
            onRead: line => { try { root.groups = JSON.parse(line).rows ?? []; } catch (e) {} }
        }
        onRunningChanged: if (!running) root.groups = []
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

    readonly property int cpuWidth: 56
    readonly property int memWidth: 70
    readonly property int killWidth: 36

    // Clickable column title with a direction arrow when it's the sort key.
    component SortHeader: Item {
        id: sh
        property string key
        property string title
        readonly property bool active: root.sortBy === key
        height: 22

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 4
            radius: 8
            color: Colors.surfaceText
            opacity: shMouse.containsMouse ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "arrow_downward"
                size: 14
                color: Colors.primary
                opacity: sh.active ? 1 : 0
                rotation: root.sortDesc ? 0 : 180
                Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: sh.title
                secondary: !sh.active
                font.weight: sh.active ? Font.DemiBold : Font.Medium
            }
        }
        MouseArea {
            id: shMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sortOn(sh.key)
        }
    }

    component Meter: Column {
        id: meter
        property string icon
        property string title
        property string value
        property real level: 0          // 0..100
        // Equal columns whatever the label lengths.
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        spacing: 5

        Row {
            width: parent.width
            spacing: 5
            MaterialIcon { anchors.verticalCenter: parent.verticalCenter; icon: meter.icon; size: 15; fill: 1; color: Colors.primary }
            Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 20; text: meter.title; secondary: true; elide: Text.ElideRight }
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
        cardWidth: 380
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

            // Header: App · CPU · Memory (CPU / Memory sort; click again flips)
            Item {
                width: parent.width
                height: 22

                Label { x: 8; anchors.verticalCenter: parent.verticalCenter; text: "App"; secondary: true }
                SortHeader { id: memHead; anchors.right: parent.right; anchors.rightMargin: root.killWidth; width: root.memWidth; key: "mem"; title: "Memory" }
                SortHeader { anchors.right: memHead.left; width: root.cpuWidth; key: "cpu"; title: "CPU" }
            }

            Column {
                width: parent.width
                spacing: 2

                Label {
                    visible: root.rows.length === 0
                    secondary: true
                    text: "Measuring…"
                    leftPadding: 8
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
                            anchors.right: pcpu.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: (prow.entry?.name || prow.g.name) + (prow.g.pids.length > 1 ? "  ·  " + prow.g.pids.length : "")
                        }
                        Label {
                            id: pcpu
                            anchors.right: pmem.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.cpuWidth
                            horizontalAlignment: Text.AlignRight
                            secondary: root.sortBy !== "cpu"
                            font.features: ({ "tnum": 1 })
                            text: prow.g.cpu.toFixed(1) + "%"
                        }
                        Label {
                            id: pmem
                            anchors.right: parent.right
                            anchors.rightMargin: root.killWidth
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.memWidth
                            horizontalAlignment: Text.AlignRight
                            secondary: root.sortBy !== "mem"
                            font.features: ({ "tnum": 1 })
                            text: root.fmtMem(prow.g.mem)
                        }
                        IconButton {
                            anchors.right: parent.right
                            anchors.rightMargin: 2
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
