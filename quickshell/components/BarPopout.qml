import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// A card that drops down from the bar, centered under `anchorItem`.
// Its own layer surface (namespace "quickshell-popout", blurred by niri).
// Modal popouts close on an outside click or Esc; non-modal ones are
// hover tooltips that never take input focus.
// Like the control center, the surface is never resized per frame (that's
// what made it choppy): it stays mapped at 1x1 while closed, takes its full
// size on open, and the reveal is animated in QML.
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
            duration: root.open ? 220 : 130
            easing.type: root.open ? Easing.OutCubic : Easing.InQuad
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

    readonly property bool shown: open || progress > 0
    visible: true
    anchors { top: true; left: true }
    margins { top: Theme.barHeight + 4; left: anchorX }
    implicitWidth: shown ? cardWidth : 1
    // Sized from the content's implicit height (childrenRect would loop).
    readonly property real contentHeight: body.children.reduce((h, c) => Math.max(h, c.y + c.implicitHeight), 0)
    implicitHeight: shown ? Math.max(1, Math.round(contentHeight + padding * 2)) : 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-popout"
    WlrLayershell.keyboardFocus: open && modal ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: shown && modal ? null : emptyRegion
    Region { id: emptyRegion }

    // Invisible fullscreen layer behind a modal popout: click outside closes.
    PanelWindow {
        screen: root.screen
        visible: root.modal && root.open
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
        visible: root.shown
        opacity: root.progress
        layer.enabled: root.progress > 0 && root.progress < 1
        Keys.onEscapePressed: root.dismissed()

        Item {
            id: body
            x: root.padding
            y: root.padding
            width: root.cardWidth - root.padding * 2
            transform: Translate { y: -10 * (1 - root.progress) }
        }
    }
}
