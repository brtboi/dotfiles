import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// StatusNotifierItem tray. Left click activates, right click opens the
// app's menu, middle click is the secondary action, scroll is forwarded.
Pill {
    id: root

    required property var window

    visible: SystemTray.items.values.length > 0
    padding: 8
    spacing: 6

    Repeater {
        model: SystemTray.items

        Item {
            id: item
            required property SystemTrayItem modelData

            implicitWidth: 20
            implicitHeight: 20

            Rectangle {
                anchors.fill: parent
                anchors.margins: -2
                radius: width / 2
                color: Colors.surfaceText
                opacity: mouse.containsMouse ? 0.10 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            IconImage {
                anchors.centerIn: parent
                implicitSize: 16
                source: item.modelData.icon
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => {
                    const t = item.modelData;
                    if (m.button === Qt.MiddleButton) {
                        t.secondaryActivate();
                    } else if (m.button === Qt.RightButton || t.onlyMenu) {
                        if (t.hasMenu) {
                            const p = item.mapToItem(null, 0, item.height + 6);
                            t.display(root.window, p.x, p.y);
                        }
                    } else {
                        t.activate();
                    }
                }
                onWheel: w => item.modelData.scroll(w.angleDelta.y / 120, false)
            }
        }
    }
}
