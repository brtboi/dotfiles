import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// Notification pop-ups, top right under the bar on the focused monitor.
// Newest on top; each slides in from the right, counts down (the bar
// along its bottom; paused while the mouse is over it) and slides out.
// Critical ones stay until dismissed. Clicks only land on the cards.
//
// One window per monitor, always mapped (1x1 px while idle): hiding a
// layer surface or moving it between monitors can hit the Qt Wayland
// screen-change crash (see DESIGN.md), so only the focused monitor's
// window shows the cards, and the others sit empty.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: root

        required property ShellScreen modelData
        screen: modelData
        readonly property bool active: modelData.name === Ui.focusedOutput()
        readonly property bool busy: active && (Notifs.popups.count > 0 || linger.running)

        readonly property int cardWidth: 340
        anchors { top: true; right: true }
        margins { top: Theme.barHeight + 4; right: Theme.edgeMargin }
        // While showing cards: tall and fixed (so a card sliding out isn't cut
        // off); input only on the cards themselves, everything else clicks
        // through.
        implicitWidth: busy ? cardWidth : 1
        implicitHeight: busy ? (screen?.height ?? 1000) - Theme.barHeight - 8 : 1
        visible: true
        Timer { id: linger; interval: 400 }
        Connections {
            target: Notifs.popups
            function onCountChanged() { if (Notifs.popups.count === 0) linger.restart(); }
        }
        mask: Region { regions: root.cardRegions }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-notifs"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // niri's blur behind each card (and nothing in the gaps between).
        property var cardRegions: []
        BackgroundEffect.blurRegion: Region {
            // Never empty (see DESIGN.md): an empty region blurs the whole surface.
            width: 1; height: 1
            regions: Ui.carrying ? [] : root.cardRegions
        }

        ListView {
            id: list
            width: root.cardWidth
            height: contentHeight
            interactive: false
            spacing: 8
            // Out of the way while a window move is snapshotted (WindowCarry).
            opacity: Ui.carrying ? 0 : 1
            Behavior on opacity { enabled: !Ui.carrying; NumberAnimation { duration: 180 } }
            model: root.active ? Notifs.popups : null

            add: Transition {
                NumberAnimation { property: "x"; from: root.cardWidth + 20; to: 0; duration: 320; easing.type: Easing.OutQuint }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
            }
            remove: Transition {
                NumberAnimation { property: "x"; to: root.cardWidth + 20; duration: 240; easing.type: Easing.InCubic }
                NumberAnimation { property: "opacity"; to: 0; duration: 240 }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic }
            }

            delegate: NotifCard {
                id: card
                required property int nid
                required property int gen
                width: root.cardWidth
                notif: Notifs.get(nid)
                maxLines: 3
                readonly property int timeout: notif ? Notifs.timeoutFor(notif) : 0
                life: timeout > 0 ? 1 : -1
                onCloseClicked: if (notif) Notifs.dismiss(notif)

                NumberAnimation on life {
                    id: countdown
                    running: card.timeout > 0
                    paused: running && card.hovered
                    from: 1; to: 0
                    duration: card.timeout
                    onFinished: Notifs.hidePopup(card.nid)
                }
                // Replaced by a newer version of itself: start the clock again.
                onGenChanged: if (timeout > 0) countdown.restart()

                readonly property Region region: Region { item: card; radius: 16 }
                Component.onCompleted: root.cardRegions = root.cardRegions.concat([region])
                Component.onDestruction: root.cardRegions = root.cardRegions.filter(r => r !== region)
            }
        }
    }
}
