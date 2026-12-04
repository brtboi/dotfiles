import Quickshell
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// KDE Connect submenu: paired devices; for a reachable one, quick actions
// (ring, ping, send clipboard, send a file, lock).
ColumnLayout {
    id: root

    required property var host
    property string selected: KdeConnect.reachable[0]?.id ?? ""
    readonly property var device: KdeConnect.devices.find(d => d.id === selected) ?? null

    spacing: 8

    component Action: Tile {
        id: act
        property string icon
        property string label
        signal activated()
        Layout.fillWidth: true
        implicitHeight: 58

        Focusable {
            anchors.fill: parent
            radius: parent.radius
            onActivated: act.activated()
            Column {
                anchors.centerIn: parent
                spacing: 3
                MaterialIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: act.icon; size: 20 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: act.label; secondary: true; font.pixelSize: Theme.fontSize - 2 }
            }
        }
    }

    PageHeader {
        Layout.fillWidth: true
        title: "KDE Connect"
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

            Label {
                width: parent.width
                leftPadding: 8
                topPadding: 8
                bottomPadding: 8
                visible: KdeConnect.devices.length === 0
                secondary: true
                text: "No paired devices. Pair one in the KDE Connect app."
                wrapMode: Text.Wrap
            }

            Repeater {
                model: KdeConnect.devices

                ListRow {
                    required property var modelData
                    width: parent.width
                    icon: modelData.name.toLowerCase().includes("tab") ? "tablet_android" : "smartphone"
                    highlighted: modelData.id === root.selected && modelData.reachable
                    title: modelData.name
                    subtitle: !modelData.reachable ? "Not reachable"
                            : modelData.battery >= 0 ? "Battery " + modelData.battery + "%" + (modelData.charging ? " · charging" : "")
                            : "Connected"
                    enabled: modelData.reachable
                    opacity: modelData.reachable ? 1 : 0.55
                    trailingIcon: modelData.id === root.selected && modelData.reachable ? "check" : ""
                    onActivated: root.selected = modelData.id
                }
            }
        }
    }

    // Actions for the selected device.
    GridLayout {
        Layout.fillWidth: true
        visible: root.device?.reachable ?? false
        columns: 3
        rowSpacing: 8
        columnSpacing: 8


        Action { icon: "ring_volume"; label: "Ring"; onActivated: KdeConnect.ring(root.selected) }
        Action { icon: "notifications_active"; label: "Ping"; onActivated: KdeConnect.ping(root.selected) }
        Action { icon: "content_paste_go"; label: "Clipboard"; onActivated: KdeConnect.sendClipboard(root.selected) }
        Action { icon: "upload_file"; label: "Send File"; onActivated: KdeConnect.shareFile(root.selected) }
        Action { icon: "lock"; label: "Lock"; onActivated: KdeConnect.lockDevice(root.selected) }
        Action {
            icon: "open_in_new"; label: "App"
            onActivated: { root.host.close(); Quickshell.execDetached(["kdeconnect-app"]); }
        }
    }
}
