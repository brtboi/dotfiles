import QtQuick
import "../components"
import "../services"

// Submenu header: back button, title, optional switch on the right.
Item {
    id: root

    property string title
    property bool hasSwitch: false
    property bool checked: false
    property bool showBack: true    // false inside the Settings window
    signal back()
    signal toggled()

    implicitHeight: 36

    Focusable {
        id: backBtn
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showBack
        width: root.showBack ? 32 : 0
        height: 32
        onActivated: root.back()

        MaterialIcon {
            anchors.centerIn: parent
            icon: "arrow_back"
            size: 20
        }
    }

    Label {
        anchors.left: backBtn.right
        anchors.leftMargin: root.showBack ? 6 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        font.pixelSize: Theme.fontSize + 3
        font.weight: Font.DemiBold
    }

    Switch {
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        visible: root.hasSwitch
        checked: root.checked
        onActivated: root.toggled()
    }
}
