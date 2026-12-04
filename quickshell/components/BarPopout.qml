import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// A card that drops down from the bar, centered under `anchorItem`.
// Its own layer surface (namespace "quickshell-popout", blurred by niri).
// Modal popouts close on an outside click or Esc; non-modal ones are
// hover tooltips that never take input focus.
PanelWindow {
    id: root

    required property Item anchorItem
    property bool open: false
    property bool modal: true
    property real cardWidth: 300
    property real padding: 14
    default property alias content: body.data
    signal dismissed()

    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 240 : 140
            easing.type: root.open ? Easing.OutQuint : Easing.InCubic
        }
    }

    property real anchorX: 0
    function reposition() {
        if (!anchorItem) return;
        const p = anchorItem.mapToItem(null, anchorItem.width / 2, 0);
        const sw = screen?.width ?? 1920;
        anchorX = Math.round(Math.max(Theme.edgeMargin, Math.min(sw - cardWidth - Theme.edgeMargin, p.x - cardWidth / 2)));
    }
    onOpenChanged: if (open) reposition()

    visible: open || progress > 0
    anchors { top: true; left: true }
    margins { top: Theme.barHeight + 4; left: anchorX }
    implicitWidth: cardWidth
    implicitHeight: Math.max(1, Math.round((body.childrenRect.height + padding * 2) * progress))
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-popout"
    WlrLayershell.keyboardFocus: open && modal ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: modal ? null : emptyRegion
    Region { id: emptyRegion }

    // Invisible fullscreen layer behind a modal popout: click outside closes.
    PanelWindow {
        screen: root.screen
        visible: root.visible && root.modal && root.open
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-popout-catcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        MouseArea { anchors.fill: parent; onClicked: root.dismissed() }
    }

    Rectangle {
        anchors.fill: parent
        radius: 22
        color: Qt.alpha(Colors.surfaceContainer, 0.78)
        border.width: 1
        border.color: Qt.alpha(Colors.outlineVariant, 0.6)
        clip: true
        focus: true
        Keys.onEscapePressed: root.dismissed()

        Item {
            id: body
            x: root.padding
            y: root.padding
            width: root.cardWidth - root.padding * 2
            opacity: root.progress
            transform: Translate { y: -8 * (1 - root.progress) }
        }
    }
}
