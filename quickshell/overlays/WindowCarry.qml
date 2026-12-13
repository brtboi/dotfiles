import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import "../services"

// Mod+Alt+Up/Down (qs ipc call win move up|down): moving a window to the
// workspace above/below normally slides it away with the workspace. Here the
// window seems to stay put while the workspaces slide behind it:
//
//   1. snapshot the screen (notification popups hidden for the moment, so
//      they don't come along) and show the window's rect from it on an
//      overlay, exactly where it is, with a copy of niri's focus ring,
//   2. tell niri to move the window,
//   3. hold the snapshot still while niri slides the workspaces, gliding it
//      to where the real window lands (a quicker spring than niri's, so it
//      gets there before much of the incoming copy shows), then fade it.
//
// Only when we know exactly where the window is (Niri.tileRect: alone in its
// column, view position pinned down) and where it will land. Otherwise, and
// for moves within a column, niri's own animation plays as usual.
Scope {
    id: root

    // {id, dir, output, src: rect, tgt: workspace id, tgtView: number|null}
    property var job: null

    function action(dir) {
        return dir === "up" ? "move-window-up-or-to-workspace-up" : "move-window-down-or-to-workspace-down";
    }
    function plain(dir) { Quickshell.execDetached(["niri", "msg", "action", action(dir)]); }

    function move(dir) {
        const w = Niri.focusedWindow;
        const ws = w ? Niri.workspaces.find(x => x.id === w.workspace_id) : null;
        const src = Niri.tileRect(w);
        const tgt = ws ? Niri.workspaces.find(x => x.output === ws.output && x.idx === ws.idx + (dir === "up" ? -1 : 1)) : null;
        if (job || !src || !tgt) { plain(dir); return; }

        const tgtView = Niri.pinnedView(tgt.id);
        job = { id: w.id, dir, output: ws.output, src, tgt: tgt.id, tgtView };
    }

    // niri/config.kdl: focus-ring (drawn around the snapshot so it covers
    // the real window's ring as it slides by) and window corner radius.
    readonly property real ringWidth: 2
    readonly property color ringColor: "#7fc8ff"
    readonly property real cornerRadius: 8

    // Where the moved window ended up, or null if we can't tell.
    function landing(j) {
        const w = Niri.windows[j.id];
        if (!w || w.workspace_id !== j.tgt || j.tgtView === null) return null;
        const span = Niri.columnSpan(w);
        if (!span || !w.layout?.tile_size) return null;
        // niri scrolls the target's view minimally to show the new column.
        const vw = Niri.viewWidth(j.tgt);
        let v = j.tgtView;
        if (span.x < v) v = span.x;
        else if (span.x + span.w > v + vw) v = span.x + span.w - vw;
        Niri.setView(j.tgt, v);
        return Qt.rect(Niri.gap + span.x - v, Theme.barHeight + Niri.gap, w.layout.tile_size[0], w.layout.tile_size[1]);
    }

    IpcHandler {
        target: "win"
        function move(dir: string): void { root.move(dir); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property var job: root.job && root.job.output === modelData.name ? root.job : null
            readonly property bool on: job !== null

            // idle → capturing → holding (snapshot up, move sent) → gliding → fading
            property string stage: "idle"
            property rect src: Qt.rect(0, 0, 1, 1)
            property rect dst: Qt.rect(0, 0, 1, 1)
            property real p: 0            // glide progress, 0..1 over glide.duration

            // Critically damped spring, like niri's default (damping-ratio
            // 1.0, stiffness 1000) but quicker: x(t) = 1 - (1 + ωt) e^(-ωt).
            function spring(t) {
                const wt = 1.8 * Math.sqrt(1000) * t;
                return 1 - (1 + wt) * Math.exp(-wt);
            }
            readonly property real k: Math.min(1, spring(p * glide.duration / 1000) / 0.9999)

            screen: modelData
            anchors { top: true; left: true }
            implicitWidth: on ? modelData.width : 1
            implicitHeight: on ? modelData.height : 1
            mask: Region {}
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-carry"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            onJobChanged: {
                if (!job) return;
                src = job.src;
                p = 0;
                snapshot.opacity = 1;
                stage = "capturing";
                Ui.carrying = true;
                // Popups showing: give them a couple of frames to vanish first.
                if (Notifs.popups.count > 0) shoot.start(); else cap.active = true;
                bail.restart();
            }

            function ready() {
                if (stage !== "capturing" || !cap.item?.hasContent || width !== modelData.width) return;
                stage = "holding";
                bail.stop();
                // Give the overlay a frame on screen before niri moves things.
                send.start();
            }
            onWidthChanged: ready()

            function finish() {
                stage = "idle";
                shoot.stop(); send.stop(); watch.stop(); bail.stop(); glide.stop(); fade.stop();
                cap.active = false;
                Ui.carrying = false;
                root.job = null;
            }

            // Capture hangs: get out of the way (and still move).
            Timer {
                id: bail
                interval: 1500
                onTriggered: {
                    if (win.stage === "capturing" && win.job) root.plain(win.job.dir);
                    win.finish();
                }
            }

            Timer {
                id: shoot
                interval: 50
                onTriggered: cap.active = true
            }

            Timer {
                id: send
                interval: 34
                onTriggered: {
                    Quickshell.execDetached(["niri", "msg", "action", root.action(win.job.dir)]);
                    watch.n = 0;
                    watch.start();
                }
            }

            // Wait for niri to report the window on the target workspace
            // (plus a beat for the rest of the layout events to land).
            Timer {
                id: watch
                property int n: 0
                property bool seen: false
                interval: 16
                repeat: true
                onRunningChanged: if (running) seen = false
                onTriggered: {
                    n++;
                    const w = Niri.windows[win.job.id];
                    if (w && w.workspace_id === win.job.tgt) {
                        if (seen) {
                            stop();
                            const d = root.landing(win.job);
                            if (d) { win.dst = d; win.stage = "gliding"; glide.start(); }
                            else { win.stage = "fading"; fade.start(); }
                            return;
                        }
                        seen = true;
                    } else if (n > 25) {          // didn't leave (or not that we saw)
                        stop();
                        win.stage = "fading";
                        fade.start();
                    }
                }
            }

            NumberAnimation {
                id: glide
                target: win; property: "p"
                from: 0; to: 1
                duration: 240
                onFinished: { win.stage = "fading"; fade.start(); }
            }
            NumberAnimation {
                id: fade
                target: snapshot; property: "opacity"
                to: 0
                duration: 140
                easing.type: Easing.OutCubic
                onFinished: win.finish()
            }

            Loader {
                id: cap
                active: false
                sourceComponent: ScreencopyView {
                    width: win.modelData.width
                    height: win.modelData.height
                    captureSource: win.modelData
                    live: false
                    paintCursor: false
                    onHasContentChanged: win.ready()
                }
            }

            Item {
                id: snapshot
                visible: win.stage !== "idle" && win.stage !== "capturing"
                x: win.src.x + (win.dst.x - win.src.x) * (win.stage === "holding" ? 0 : win.k)
                y: win.src.y + (win.dst.y - win.src.y) * (win.stage === "holding" ? 0 : win.k)
                width: win.src.width + (win.dst.width - win.src.width) * (win.stage === "holding" ? 0 : win.k)
                height: win.src.height + (win.dst.height - win.src.height) * (win.stage === "holding" ? 0 : win.k)

                ShaderEffectSource {
                    id: shot
                    anchors.fill: parent
                    sourceItem: cap.item
                    sourceRect: win.src
                    hideSource: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: shot
                    maskEnabled: true
                    maskSource: corners
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                Rectangle {
                    id: corners
                    anchors.fill: parent
                    radius: root.cornerRadius
                    visible: false
                    layer.enabled: true
                }
                Rectangle {
                    anchors { fill: parent; margins: -root.ringWidth }
                    radius: root.cornerRadius + root.ringWidth
                    color: "transparent"
                    border { width: root.ringWidth; color: root.ringColor }
                }
            }
        }
    }
}
