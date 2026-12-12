import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import QtQuick
import "../components"
import "../services"

// One notification: app icon (or its image), app name · age, a close
// button on hover, the summary and up to `maxLines` of body, and its
// action buttons. Click it for the default action. As a pop-up
// (`life` set) a thin bar along the bottom shows the time left.
Item {
    id: root

    required property var notif           // Notification (may go null when closed)
    property int maxLines: 3
    property real life: -1                 // 1 → 0 time left; -1 = no bar
    property bool glass: true              // own background (pop-ups); history rows sit on the panel's glass
    readonly property bool hovered: hover.hovered
    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property var actions: (notif?.actions ?? []).filter(a => a.identifier !== "default" && a.text !== "")

    signal closeClicked()

    implicitHeight: content.implicitHeight + 24
    implicitWidth: 340

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        visible: root.glass
        radius: 16
        color: Qt.alpha(Theme.glassTint, Theme.glassOpacity)
        border.width: 1
        border.color: root.critical ? Qt.alpha(Colors.error, 0.7) : Qt.alpha(Colors.outlineVariant, Theme.glassOutline)
    }
    // Hover state layer.
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Colors.surfaceText
        opacity: click.pressed ? 0.08 : root.hovered ? 0.04 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    MouseArea {
        id: click
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.notif) Notifs.activate(root.notif)
    }

    Row {
        id: content
        x: 12
        y: 12
        width: parent.width - 24
        spacing: 10

        // App icon, or the notification's own image (avatar, album art).
        Item {
            id: art
            width: 32
            height: 32
            readonly property string image: root.notif?.image ?? ""
            readonly property string appIcon: {
                const i = root.notif?.appIcon ?? "";
                if (i.startsWith("/") || i.startsWith("file:")) return i;
                const e = root.notif?.desktopEntry ? DesktopEntries.byId(root.notif.desktopEntry) : null;
                return Quickshell.iconPath(i || e?.icon || (root.notif?.appName ?? "").toLowerCase(), true);
            }
            ClippingRectangle {
                anchors.fill: parent
                radius: 8
                visible: art.image !== ""
                color: "transparent"
                Image {
                    anchors.fill: parent
                    source: art.image
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(64, 64)
                }
            }
            IconImage {
                visible: art.image === "" && art.appIcon !== ""
                anchors.centerIn: parent
                implicitSize: 26
                source: art.appIcon
                asynchronous: true
            }
            MaterialIcon {
                visible: art.image === "" && art.appIcon === ""
                anchors.centerIn: parent
                icon: root.critical ? "warning" : "notifications"
                size: 22
                color: root.critical ? Colors.error : Colors.primary
            }
        }

        Column {
            width: parent.width - 42
            spacing: 3

            Item {
                width: parent.width
                height: 16
                Label {
                    anchors.left: parent.left
                    anchors.right: closeBtn.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    secondary: true
                    text: (root.notif?.appName || "Notification") + "  ·  " + Notifs.ago(root.notif?.id ?? -1)
                }
                IconButton {
                    id: closeBtn
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    size: 20
                    icon: "close"
                    iconColor: Colors.surfaceVariantText
                    opacity: root.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    onClicked: root.closeClicked()
                }
            }
            Label {
                width: parent.width
                visible: text !== ""
                text: root.notif?.summary ?? ""
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: root.notif?.body ?? ""
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.maxLines
                elide: Text.ElideRight
                color: Colors.surfaceVariantText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                lineHeight: 1.1
            }

            // Action buttons ("Reply", "Mark as read", ...).
            Flow {
                width: parent.width
                visible: root.actions.length > 0
                spacing: 6
                topPadding: 4
                Repeater {
                    model: root.actions
                    delegate: Rectangle {
                        required property var modelData
                        height: 26
                        width: actLabel.implicitWidth + 22
                        radius: 13
                        color: Qt.alpha(Colors.surfaceContainerHighest, actMouse.containsMouse ? 0.9 : 0.6)
                        Label {
                            id: actLabel
                            anchors.centerIn: parent
                            text: parent.modelData.text
                            color: Colors.primary
                        }
                        MouseArea {
                            id: actMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                parent.modelData.invoke();
                                if (root.notif && !root.notif.resident) Notifs.dismiss(root.notif);
                            }
                        }
                    }
                }
            }
        }
    }

    // Time left (pop-ups): a thin line along the bottom edge, inside the
    // rounded corners.
    Item {
        visible: root.life >= 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 1
        height: 2
        Rectangle {
            width: parent.width
            height: parent.height
            radius: 1
            color: Colors.surfaceText
            opacity: 0.08
        }
        Rectangle {
            width: parent.width * Math.max(0, root.life)
            height: parent.height
            radius: 1
            color: root.critical ? Colors.error : Colors.primary
            opacity: 0.8
        }
    }
}
