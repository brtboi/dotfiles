import QtQuick
import "../components"
import "../services"

// Row in a control-center submenu: leading icon, title/subtitle, trailing icon.
Focusable {
    id: root

    property string icon
    // Faint full glyph drawn behind `icon`, e.g. "wifi" behind "wifi_1_bar":
    // partial-signal glyphs only draw the bottom of the fan, so on their own
    // they look low in the circle.
    property string iconBackdrop: ""
    property bool iconFilled: false
    property bool highlighted: false        // e.g. connected network / active device
    property string title
    property string subtitle: ""
    property string trailingIcon: ""
    property bool busy: false

    implicitHeight: subtitle ? 48 : 40
    radius: 12

    // Keep keyboard-focused rows scrolled into view.
    onActiveFocusChanged: if (activeFocus) ensureVisible()
    function ensureVisible() {
        let p = parent;
        while (p && !p.ensureItemVisible) p = p.parent;
        if (p) p.ensureItemVisible(root);
    }

    Rectangle {
        id: badge
        x: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: root.highlighted ? Colors.primary : Colors.surfaceContainerHighest
        Behavior on color { ColorAnimation { duration: 180 } }

        MaterialIcon {
            anchors.centerIn: parent
            visible: root.iconBackdrop !== "" && root.iconBackdrop !== root.icon
            icon: root.iconBackdrop
            size: 17
            fill: 1
            color: root.highlighted ? Colors.primaryText : Colors.surfaceText
            opacity: 0.25
        }
        MaterialIcon {
            anchors.centerIn: parent
            icon: root.icon
            size: 17
            fill: root.iconFilled || root.highlighted ? 1 : 0
            color: root.highlighted ? Colors.primaryText : Colors.surfaceText
        }
    }

    Column {
        anchors.left: badge.right
        anchors.leftMargin: 10
        anchors.right: trailing.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Label { width: parent.width; text: root.title }
        Label { width: parent.width; text: root.subtitle; secondary: true; visible: root.subtitle !== "" }
    }

    Item {
        id: trailing
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18

        MaterialIcon {
            anchors.centerIn: parent
            visible: !root.busy
            icon: root.trailingIcon
            size: 18
            color: Colors.surfaceVariantText
        }
        MaterialIcon {
            anchors.centerIn: parent
            visible: root.busy
            icon: "progress_activity"
            size: 18
            color: Colors.primary
            RotationAnimation on rotation { running: root.busy; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
    }
}
