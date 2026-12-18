import Quickshell
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Power submenu.
ColumnLayout {
    id: root

    required property var host

    spacing: 8

    function run(cmd) {
        root.host.close();
        Quickshell.execDetached(cmd);
    }

    PageHeader {
        Layout.fillWidth: true
        title: "Power"
        showBack: !(root.host.embedded ?? false)
        onBack: root.host.pop()
    }

    Tile {
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 12

        Column {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 2

            ListRow { width: parent.width; icon: "lock"; title: "Lock"; onActivated: root.run(["sh", "-c", "~/.config/niri/scripts/lock.sh"]) }
            ListRow { width: parent.width; icon: "bedtime"; title: "Sleep"; onActivated: root.run(["systemctl", "suspend"]) }
            ListRow { width: parent.width; icon: "logout"; title: "Log Out"; onActivated: root.run(["niri", "msg", "action", "quit", "--skip-confirmation"]) }
            ListRow { width: parent.width; icon: "restart_alt"; title: "Restart"; onActivated: root.run(["systemctl", "reboot"]) }
            ListRow { width: parent.width; icon: "power_settings_new"; title: "Shut Down"; onActivated: root.run(["systemctl", "poweroff"]) }
        }
    }
}
