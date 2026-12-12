import Quickshell
import QtQuick
import QtQuick.Layouts
import "../components"
import "../controlcenter"
import "../notifications"
import "../services"

// Bell: notification history. Shows a dot while there are unread ones and
// a slashed bell with Do Not Disturb on. Click opens the history popout
// (newest first; click one to open it, × to dismiss, Clear all); right
// click toggles Do Not Disturb.
Pill {
    id: root

    property string screenName
    readonly property bool open: Ui.popout === "notifs" && Ui.popoutOutput === screenName
    onOpenChanged: if (open) Notifs.markRead()

    padding: 0
    implicitWidth: Theme.pillHeight

    IconButton {
        Layout.leftMargin: 3
        icon: Dnd.enabled ? "notifications_off" : Notifs.unread > 0 ? "notifications_unread" : "notifications"
        fill: root.open ? 1 : 0
        iconColor: Notifs.unread > 0 && !Dnd.enabled ? Colors.primary : Colors.surfaceText
        onClicked: m => {
            if (m.button === Qt.RightButton) Dnd.toggle();
            else Ui.togglePopout("notifs", root.screenName);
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
            spacing: 10

            RowLayout {
                width: parent.width
                spacing: 4

                Label {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: "Notifications"
                    font.pixelSize: Theme.fontSize + 2
                    font.weight: Font.DemiBold
                }
                IconButton {
                    size: 28
                    icon: Dnd.enabled ? "notifications_off" : "notifications_active"
                    fill: Dnd.enabled ? 1 : 0
                    iconColor: Dnd.enabled ? Colors.primary : Colors.surfaceVariantText
                    onClicked: Dnd.toggle()
                }
                IconButton {
                    size: 28
                    visible: Notifs.count > 0
                    icon: "clear_all"
                    iconColor: Colors.surfaceVariantText
                    onClicked: Notifs.clearAll()
                }
            }

            Label {
                visible: Dnd.enabled
                leftPadding: 4
                secondary: true
                text: "Do Not Disturb is on: notifications won't pop up"
            }

            ScrollList {
                width: parent.width
                maxHeight: 460
                spacing: 4
                visible: Notifs.count > 0

                Repeater {
                    model: Notifs.history
                    delegate: NotifCard {
                        required property var modelData
                        width: parent?.width ?? 352
                        notif: modelData
                        glass: false
                        maxLines: 4
                        onCloseClicked: Notifs.dismiss(modelData)
                    }
                }
            }

            // Empty state.
            Column {
                visible: Notifs.count === 0
                width: parent.width
                topPadding: 18
                bottomPadding: 22
                spacing: 6
                MaterialIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    icon: "notifications_none"
                    size: 32
                    color: Colors.outline
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    secondary: true
                    text: "No notifications"
                }
            }
        }
    }
}
