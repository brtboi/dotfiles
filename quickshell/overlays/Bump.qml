import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../services"

// "Can't go further": a quick damped shake of the screen below the bar
// when Mod+arrow has nowhere to move focus. niri decides nothing here; the
// bind runs niri/scripts/focus-or-bump, which works out whether focus is at
// an edge and either moves it or calls
//   qs ipc call nav bump left|right|up|down
//
// niri can't move windows for us, so this shakes a snapshot: on a bump the
// focused screen's overlay grows to full size (click-through, no keyboard),
// grabs one frame, and wiggles it in the bump's direction for ~300 ms over
// an unmoved copy (so the edge that's uncovered shows the same pixels, not
// a gap). Otherwise it's a 1x1 click-through surface, never re-created.
// The ScreencopyView's captureSource stays constant (changing it while
// surfaces come and go crashes Qt Wayland).
Scope {
    id: root

    signal bump(string dir, string output)

    IpcHandler {
        target: "nav"
        function bump(dir: string): void { root.bump(dir, Ui.focusedOutput()); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            property bool on: false
            property string dir: "right"
            property real shift: 0
            readonly property bool horizontal: dir === "left" || dir === "right"
            readonly property real sign: dir === "left" || dir === "up" ? -1 : 1
            readonly property real top: Theme.barHeight
            readonly property real amp: 10

            screen: modelData
            anchors { top: true; left: true }
            implicitWidth: on ? modelData.width : 1
            implicitHeight: on ? modelData.height : 1
            mask: Region {}
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-bump"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Connections {
                target: root
                function onBump(dir, output) {
                    if (output !== win.modelData.name) return;
                    win.dir = dir;
                    if (shake.running) { shake.restart(); return; }   // held key: keep shaking
                    win.on = true;
                    snap.captureFrame();
                    waitFrame.tries = 0;
                    waitFrame.restart();
                }
            }
            // The capture lands a frame or two later; then shake.
            Timer {
                id: waitFrame
                property int tries: 0
                interval: 40
                onTriggered: {
                    if (!snap.hasContent && ++tries < 5) { restart(); return; }
                    if (snap.hasContent) shake.restart(); else win.on = false;
                }
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: win; property: "shift"; to: win.amp * win.sign; duration: 45; easing.type: Easing.OutQuad }
                NumberAnimation { target: win; property: "shift"; to: -0.7 * win.amp * win.sign; duration: 75; easing.type: Easing.InOutQuad }
                NumberAnimation { target: win; property: "shift"; to: 0.4 * win.amp * win.sign; duration: 70; easing.type: Easing.InOutQuad }
                NumberAnimation { target: win; property: "shift"; to: -0.15 * win.amp * win.sign; duration: 60; easing.type: Easing.InOutQuad }
                NumberAnimation { target: win; property: "shift"; to: 0; duration: 55; easing.type: Easing.OutQuad }
                onFinished: win.on = false
            }

            ScreencopyView {
                id: snap
                width: win.modelData.width
                height: win.modelData.height
                captureSource: win.modelData
                live: false
                paintCursor: false
            }

            // Below the bar: an unmoved copy, and the moving one on top.
            Item {
                y: win.top
                width: win.modelData.width
                height: win.modelData.height - win.top
                clip: true
                visible: win.on && shake.running

                ShaderEffectSource {
                    anchors.fill: parent
                    sourceItem: snap
                    hideSource: true
                    sourceRect: Qt.rect(0, win.top, parent.width, parent.height)
                }
                ShaderEffectSource {
                    x: win.horizontal ? win.shift : 0
                    y: win.horizontal ? 0 : win.shift
                    width: parent.width
                    height: parent.height
                    sourceItem: snap
                    sourceRect: Qt.rect(0, win.top, parent.width, parent.height)
                }
            }
        }
    }
}
