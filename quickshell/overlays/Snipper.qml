import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "../components"
import "../controlcenter"
import "../services"

// The snipping tool's overlay (state + saving in services/Snip.qml).
//
// One surface per screen, mapped at 1x1 and click-through while closed
// (see DESIGN.md). On open each screen first snapshots itself while still
// invisible, then goes full screen showing that frozen frame, dimmed. A
// press starts a fresh box, release captures it: no confirm step. The card
// with the hints (and the settings, Tab) sits bottom middle on the focused
// screen, which also takes the keyboard.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property var modelData
        readonly property bool main: Snip.output === modelData.name
        // Full screen only once the snapshot is in, so it never shows itself.
        property bool frozen: false
        readonly property bool on: Snip.open && frozen
        property bool busy: false          // grabbing: show the plain frozen frame

        screen: modelData
        anchors { top: true; left: true }
        implicitWidth: on ? modelData.width : 1
        implicitHeight: on ? modelData.height : 1
        mask: on ? null : noInput
        Region { id: noInput }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-snip"
        WlrLayershell.keyboardFocus: on && main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Connections {
            target: Snip
            function onSessionChanged() {
                win.frozen = false;
                win.busy = false;
                win.pending = undefined;
                drag.reset();
                // Two copies of the same moment, taken while we're still an
                // invisible 1x1: the ScreencopyView is what you see, grim's
                // file is what gets saved (Qt can't save the view at exact
                // pixels on a fractional scale).
                snap.captureFrame();
                grim.ok = false;
                grim.running = false;
                grim.command = ["grim", "-o", win.modelData.name, "-t", "ppm"]
                    .concat(Snip.cursor ? ["-c"] : [], [win.shot]);
                grim.running = true;
                freeze.restart();
            }
            function onOpenChanged() {
                if (Snip.open) return;
                win.frozen = false;
                freeze.stop();
                // Cancelled: drop the unused grab (a full-screen ppm in RAM).
                if (!win.busy) Quickshell.execDetached(["sh", "-c", 'sleep 1; rm -f "$1"', "sh", win.shot]);
            }
        }
        // The capture lands within a frame or two; wait a little longer so
        // it's never our own overlay.
        Timer {
            id: freeze
            interval: 90
            onTriggered: {
                if (!Snip.open) return;
                if (Snip.instant) { if (win.main) win.capture(null); return; }
                win.frozen = true;
                root.forceActiveFocus();
            }
        }

        // The card's actions (keys and the clickable hints).
        function act(what) {
            if (what === "full") Snip.fullScreenRequested(Snip.hoverOutput || Snip.output);   // screen under the pointer
            else if (what === "window") Snip.window();
            else if (what === "settings") { Snip.settingsOpen = !Snip.settingsOpen; settings.current = 0; }
            else Snip.hide();
        }

        readonly property string shot: `${Snip.runDir}/snip-${modelData.name}.ppm`
        Process {
            id: grim
            property bool ok: false
            onExited: code => {
                ok = code === 0;
                if (win.pending !== undefined) win.save();
            }
        }

        // Logical → physical px.
        readonly property real k: snap.sourceSize.width > 0 ? snap.sourceSize.width / modelData.width : 1

        // rect: logical box on this screen, or null for the whole screen.
        property var pending: undefined
        function capture(rect) {
            busy = true;
            pending = rect ? Qt.rect(Math.round(rect.x * k), Math.round(rect.y * k),
                                     Math.max(1, Math.round(rect.width * k)), Math.max(1, Math.round(rect.height * k)))
                           : null;
            if (grim.running) return;   // save() when it's done
            save();
        }
        function save() {
            if (grim.ok) { finish(shot); return; }
            // No grim: save the view itself (can be a pixel off at
            // fractional scales).
            const out = `${Snip.runDir}/snip-${modelData.name}.png`;
            snap.grabToImage(res => {
                res.saveToFile(out);
                win.finish(out);
            }, Qt.size(snap.sourceSize.width / win.devicePixelRatio, snap.sourceSize.height / win.devicePixelRatio));
        }
        function finish(src) {
            const rect = pending;
            pending = undefined;
            Snip.hide();
            Snip.finish(src, rect);
        }

        Item {
            id: root
            anchors.fill: parent
            visible: win.on
            focus: true

            Keys.onPressed: e => {
                if (win.busy) return;
                if (e.key === Qt.Key_Escape) {
                    if (Snip.settingsOpen) Snip.settingsOpen = false; else Snip.hide();
                } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                    Snip.settingsOpen = !Snip.settingsOpen;
                    settings.current = 0;
                } else if (Snip.settingsOpen && (e.key === Qt.Key_Down || e.key === Qt.Key_J)) {
                    settings.current = (settings.current + 1) % settings.rows.length;
                } else if (Snip.settingsOpen && (e.key === Qt.Key_Up || e.key === Qt.Key_K)) {
                    settings.current = (settings.current + settings.rows.length - 1) % settings.rows.length;
                } else if (Snip.settingsOpen && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) {
                    settings.rows[settings.current].run();
                } else if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                    win.act("full");
                } else if (e.key === Qt.Key_W) {
                    win.act("window");
                } else return;
                e.accepted = true;
            }

            ScreencopyView {
                id: snap
                width: win.modelData.width
                height: win.modelData.height
                captureSource: win.modelData
                live: false
                paintCursor: Snip.cursor
            }

            // Dim everything but the box.
            Item {
                anchors.fill: parent
                visible: !win.busy
                readonly property color shade: Qt.rgba(0, 0, 0, 0.45)
                Rectangle { x: 0; y: 0; width: parent.width; height: drag.box.y; color: parent.shade }
                Rectangle { x: 0; y: drag.box.y + drag.box.height; width: parent.width; height: parent.height - y; color: parent.shade }
                Rectangle { x: 0; y: drag.box.y; width: drag.box.x; height: drag.box.height; color: parent.shade }
                Rectangle { x: drag.box.x + drag.box.width; y: drag.box.y; width: parent.width - x; height: drag.box.height; color: parent.shade }

                Rectangle {
                    visible: drag.active
                    x: drag.box.x - 1; y: drag.box.y - 1
                    width: drag.box.width + 2; height: drag.box.height + 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: Colors.primary
                }

                // Size, in real pixels.
                Rectangle {
                    visible: drag.active && drag.box.width > 2
                    readonly property bool below: drag.box.y + drag.box.height + height + 10 < win.height
                    x: Math.round(Math.min(drag.box.x, win.width - width - 4))
                    y: Math.round(below ? drag.box.y + drag.box.height + 6 : drag.box.y - height - 6)
                    width: sizeText.implicitWidth + 14
                    height: 22
                    radius: 11
                    color: Qt.alpha(Colors.surfaceContainer, 0.92)
                    Label {
                        id: sizeText
                        anchors.centerIn: parent
                        secondary: true
                        font.features: { "tnum": 1 }
                        text: `${Math.round(drag.box.width * win.k)} × ${Math.round(drag.box.height * win.k)}`
                    }
                }
            }

            MouseArea {
                id: drag
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.CrossCursor
                enabled: !win.busy

                property bool active: false
                property point start: Qt.point(0, 0)
                property point end: Qt.point(0, 0)
                readonly property rect box: active
                    ? Qt.rect(Math.min(start.x, end.x), Math.min(start.y, end.y),
                              Math.abs(end.x - start.x), Math.abs(end.y - start.y))
                    : Qt.rect(0, 0, 0, 0)
                function reset() { active = false; }
                function clamp(m) {
                    return Qt.point(Math.max(0, Math.min(win.width, Math.round(m.x))),
                                    Math.max(0, Math.min(win.height, Math.round(m.y))));
                }

                onEntered: Snip.hoverOutput = win.modelData.name
                onPositionChanged: m => {
                    Snip.hoverOutput = win.modelData.name;
                    if (pressed) end = clamp(m);
                }
                onPressed: m => {
                    Snip.settingsOpen = false;
                    start = clamp(m);
                    end = start;
                    active = true;
                }
                onReleased: m => {
                    end = clamp(m);
                    const b = box;
                    if (b.width < 4 || b.height < 4) { active = false; return; }
                    win.capture(b);
                }
            }

            // ---------- card: hints + settings, bottom middle ----------
            Column {
                visible: win.main && !win.busy
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 40
                spacing: 8
                // Fade out of the way while dragging.
                opacity: drag.active ? 0.15 : 1
                Behavior on opacity { NumberAnimation { duration: 120 } }

                Rectangle {
                    id: settings
                    visible: Snip.settingsOpen
                    width: hints.width
                    height: settingsCol.implicitHeight + 12
                    radius: 22
                    color: Qt.rgba(Colors.surfaceContainer.r, Colors.surfaceContainer.g, Colors.surfaceContainer.b, 1)
                    border.width: 1
                    border.color: Qt.alpha(Colors.outlineVariant, Theme.glassOutline)

                    property int current: 0
                    readonly property var rows: [
                        { title: "Save a copy", sub: "Otherwise only to the clipboard", key: "save",
                          run: () => Snip.set("save", !Snip.save) },
                        { title: "Save to", sub: Snip.tildify(Snip.folder), key: "", icon: "edit",
                          run: () => Snip.chooseFolder() },
                        { title: "Show a notification", sub: "Click it to open the screenshot", key: "notify",
                          run: () => Snip.set("notify", !Snip.notify) },
                        { title: "Include the pointer", sub: "Takes effect next time", key: "cursor",
                          run: () => Snip.set("cursor", !Snip.cursor) },
                        { title: "Open screenshots folder", sub: "", key: "", icon: "open_in_new",
                          run: () => Snip.openFolder() },
                    ]

                    MouseArea { anchors.fill: parent }   // don't start a snip here

                    Column {
                        id: settingsCol
                        x: 6; y: 6
                        width: parent.width - 12

                        Repeater {
                            model: settings.rows.length
                            delegate: Rectangle {
                                id: row
                                required property int index
                                readonly property var entry: settings.rows[index]
                                readonly property bool on: entry.key !== "" && Snip[entry.key]
                                width: settingsCol.width
                                height: entry.sub ? 48 : 40
                                radius: 16
                                color: settings.current === index || rowMouse.containsMouse
                                    ? Qt.alpha(Colors.surfaceText, rowMouse.pressed ? 0.14 : 0.08) : "transparent"
                                Behavior on color { ColorAnimation { duration: 110 } }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: settings.current = row.index
                                    onClicked: row.entry.run()
                                }
                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: tail.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    Label { width: parent.width; text: row.entry.title }
                                    Label { width: parent.width; text: row.entry.sub; secondary: true; visible: text !== "" }
                                }
                                Item {
                                    id: tail
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44; height: 24
                                    Switch {
                                        anchors.fill: parent
                                        visible: row.entry.key !== ""
                                        checked: row.on
                                        onActivated: row.entry.run()
                                    }
                                    MaterialIcon {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: row.entry.key === ""
                                        icon: row.entry.icon ?? ""
                                        size: 18
                                        color: Colors.surfaceVariantText
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: hints
                    width: hintRow.implicitWidth + 28
                    height: 48
                    radius: 24
                    color: Qt.rgba(Colors.surfaceContainer.r, Colors.surfaceContainer.g, Colors.surfaceContainer.b, 1)
                    border.width: 1
                    border.color: Qt.alpha(Colors.outlineVariant, Theme.glassOutline)

                    MouseArea { anchors.fill: parent }

                    Row {
                        id: hintRow
                        anchors.centerIn: parent
                        spacing: 10

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "screenshot_region"
                            size: 18
                            color: Colors.primary
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Click and drag to screenshot a selection"
                        }
                        Item { width: 6; height: 1 }
                        Repeater {
                            model: [["Space", "Full screen", "full"], ["W", "Window", "window"],
                                    ["Tab", "Settings", "settings"], ["Esc", "Cancel", "cancel"]]
                            delegate: Item {
                                id: chip
                                required property var modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: chipRow.implicitWidth
                                height: 28
                                Row {
                                    id: chipRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: keyText.implicitWidth + 12
                                        height: 20
                                        radius: 6
                                        color: chipMouse.containsMouse ? Colors.secondaryContainer : Colors.surfaceContainerHighest
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                        Label {
                                            id: keyText
                                            anchors.centerIn: parent
                                            secondary: true
                                            color: chipMouse.containsMouse ? Colors.secondaryContainerText : Colors.surfaceVariantText
                                            text: chip.modelData[0]
                                        }
                                    }
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        secondary: true
                                        color: chipMouse.containsMouse ? Colors.surfaceText : Colors.surfaceVariantText
                                        text: chip.modelData[1]
                                    }
                                }
                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.act(chip.modelData[2])
                                }
                            }
                        }
                    }
                }
            }
        }

        // Space: the screen under the pointer grabs itself.
        Connections {
            target: Snip
            function onFullScreenRequested(name) { if (name === win.modelData.name && win.on) win.capture(null); }
        }
    }
}
