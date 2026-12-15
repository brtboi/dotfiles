import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import "../services"

// A frosted-glass card that drops down from the bar, centered under
// `anchorItem`. Same model as the control center: one surface covering the
// screen below the bar (bar stays clickable), resized only on open/close,
// a Glass background (tint + outline only), and a GPU clip reveal. The
// blur is niri's, live the whole time: BackgroundEffect asks niri to blur
// exactly the card's area, which follows the reveal and slides. Modal popouts close on Esc or a click anywhere outside the
// card: below the bar via this surface, on the bar (except the popout's own
// pill, which toggles it) and on other screens via Ui.outsideClick (see
// Bar.qml). Non-modal ones are hover tooltips, fully click-through.
PanelWindow {
    id: root

    required property Item anchorItem
    property bool open: false
    property bool modal: true
    property real cardWidth: 300
    property real padding: 14
    default property alias content: body.data
    // Drawn behind the content, filling the card, clipped to its shape.
    property alias backdrop: backdropItem.data
    signal dismissed()

    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 280 : 200
            easing.type: root.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    property real anchorX: 0
    function reposition() {
        if (!anchorItem) return;
        const p = anchorItem.mapToItem(null, anchorItem.width / 2, 0);
        const sw = screen?.width ?? 1920;
        anchorX = Math.round(Math.max(Theme.edgeMargin, Math.min(sw - cardWidth - Theme.edgeMargin, p.x - cardWidth / 2)));
    }
    onOpenChanged: if (open) { reposition(); if (modal) Ui.popoutAnchor = anchorItem; }
    // Slide along when the anchor changes while open (tooltips moving
    // between icons). The snapshot blur covers the move.
    onAnchorItemChanged: if (open) reposition()
    Behavior on anchorX { enabled: root.progress === 1; NumberAnimation { id: slideAnim; duration: 220; easing.type: Easing.OutCubic } }

    readonly property bool shown: open || progress > 0
    // Sized from the content's implicit height (childrenRect would loop).
    readonly property real contentHeight: body.children.reduce((h, c) => Math.max(h, c.y + c.implicitHeight), 0)
    readonly property real fullHeight: Math.round(contentHeight + padding * 2)
    // Follows fullHeight smoothly while open (content changes, submenus).
    property real shownHeight: fullHeight
    Behavior on shownHeight { enabled: root.progress === 1; NumberAnimation { id: heightAnim; duration: 220; easing.type: Easing.OutCubic } }

    // niri's live blur behind exactly the card (it follows the clip and
    // slides); off for the last bit of a close, which is a fade.
    BackgroundEffect.blurRegion: Region {
        item: root.shown && root.progress > 0.1 ? card : null
        radius: 22
        // Never empty: niri treats an empty blur region as the whole
        // surface and saturates the entire screen, so "off" is 1x1 px.
        width: 1; height: 1
    }

    visible: true
    anchors { top: true; left: true }
    margins { top: Theme.barHeight }
    implicitWidth: shown ? (screen?.width ?? 1) : 1
    implicitHeight: shown ? (screen?.height ?? 1) - Theme.barHeight : 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-popout"
    WlrLayershell.keyboardFocus: open && modal ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: shown && modal ? null : emptyRegion
    Region { id: emptyRegion }

    // Outside click → close.
    MouseArea {
        anchors.fill: parent
        enabled: root.open && root.modal
        onClicked: root.dismissed()
    }

    Item {
        id: card
        x: root.anchorX
        y: 4
        width: root.cardWidth
        height: root.shownHeight * root.progress
        visible: root.shown
        clip: true
        opacity: Math.min(1, root.progress * 4)
        focus: true
        Keys.onEscapePressed: root.dismissed()

        MouseArea { anchors.fill: parent }   // swallow clicks inside

        Glass {
            id: glass
            width: parent.width
            height: parent.height
            radius: 22
        }

        ClippingRectangle {
            width: parent.width
            height: parent.height
            radius: 22
            color: "transparent"
            Item { id: backdropItem; width: root.cardWidth; height: root.shownHeight }
        }

        Item {
            id: body
            x: root.padding
            y: root.padding
            width: root.cardWidth - root.padding * 2
            opacity: Math.min(1, root.progress * 1.4)
        }
    }
}
