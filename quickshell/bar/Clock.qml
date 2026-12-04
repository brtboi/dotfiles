import Quickshell
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Date + time pill. Click (left or right) opens a calendar popout: today's
// date, a month grid (scroll or arrows to change month, slides in the
// direction of travel), and a Today button.
Pill {
    id: root

    property string screenName
    readonly property bool open: Ui.popout === "calendar" && Ui.popoutOutput === screenName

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

    MouseArea {
        parent: root
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: Ui.togglePopout("calendar", root.screenName)
    }

    // ---------------- calendar popout ----------------

    // Month on display, as (year, month 0-11).
    property int viewYear: clock.date.getFullYear()
    property int viewMonth: clock.date.getMonth()
    onOpenChanged: if (open) { viewYear = clock.date.getFullYear(); viewMonth = clock.date.getMonth(); }

    function shiftMonth(d) {
        let m = viewMonth + d, y = viewYear;
        while (m < 0) { m += 12; y--; }
        while (m > 11) { m -= 12; y++; }
        slide.from = d > 0 ? 24 : -24;
        viewYear = y; viewMonth = m;
        monthAnim.restart();
    }
    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }

    BarPopout {
        anchorItem: root
        screen: root.QsWindow.window?.screen ?? null
        open: root.open
        cardWidth: 300
        onDismissed: Ui.popout = ""

        Column {
            width: parent.width
            spacing: 10

            // Today
            Column {
                width: parent.width
                spacing: 0
                Label {
                    text: Qt.formatDateTime(clock.date, "dddd")
                    color: Colors.primary
                    font.weight: Font.DemiBold
                }
                Label {
                    text: Qt.formatDateTime(clock.date, "MMMM d, yyyy")
                    font.pixelSize: Theme.fontSize + 6
                    font.weight: Font.DemiBold
                }
            }

            // Month header: "December 2026"   ‹ • ›
            Item {
                width: parent.width
                height: 30
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 4
                    text: Qt.formatDate(new Date(root.viewYear, root.viewMonth, 1), "MMMM yyyy")
                    font.weight: Font.Bold
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    IconButton { size: 28; icon: "chevron_left"; onClicked: root.shiftMonth(-1) }
                    IconButton {
                        size: 28; icon: "today"
                        readonly property bool here: root.viewYear === clock.date.getFullYear() && root.viewMonth === clock.date.getMonth()
                        opacity: here ? 0.35 : 1
                        onClicked: if (!here) root.shiftMonth((clock.date.getFullYear() - root.viewYear) * 12 + clock.date.getMonth() - root.viewMonth)
                    }
                    IconButton { size: 28; icon: "chevron_right"; onClicked: root.shiftMonth(1) }
                }
            }

            // Weekday initials + 6x7 day grid.
            Item {
                id: gridBox
                width: parent.width
                height: grid.implicitHeight + 22
                clip: true

                WheelHandler { onWheel: e => root.shiftMonth(e.angleDelta.y < 0 ? 1 : -1) }

                Row {
                    id: weekdays
                    width: parent.width
                    Repeater {
                        model: ["S", "M", "T", "W", "T", "F", "S"]
                        Label {
                            required property string modelData
                            width: gridBox.width / 7
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            secondary: true
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Grid {
                    id: grid
                    y: 22
                    width: parent.width
                    columns: 7
                    opacity: 1
                    transform: Translate { id: gridShift }

                    ParallelAnimation {
                        id: monthAnim
                        NumberAnimation { id: slide; target: gridShift; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                        NumberAnimation { target: grid; property: "opacity"; from: 0.2; to: 1; duration: 200 }
                    }

                    Repeater {
                        model: 42
                        Item {
                            id: cell
                            required property int index
                            readonly property date day: {
                                const first = new Date(root.viewYear, root.viewMonth, 1);
                                return new Date(root.viewYear, root.viewMonth, 1 - first.getDay() + index);
                            }
                            readonly property bool inMonth: day.getMonth() === root.viewMonth
                            readonly property bool today: root.sameDay(day, clock.date)
                            width: grid.width / 7
                            height: 32

                            Rectangle {
                                anchors.centerIn: parent
                                width: 30; height: 30; radius: 15
                                color: cell.today ? Colors.primary : Colors.surfaceText
                                opacity: cell.today ? 1 : dayMouse.containsMouse ? 0.08 : 0
                            }
                            Label {
                                anchors.centerIn: parent
                                text: cell.day.getDate()
                                font.features: ({ "tnum": 1 })
                                font.weight: cell.today ? Font.Bold : Font.Medium
                                color: cell.today ? Colors.primaryText : cell.inMonth ? Colors.surfaceText : Colors.outline
                            }
                            MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true }
                        }
                    }
                }
            }
        }
    }
}
