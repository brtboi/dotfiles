import QtQuick
import "../components"
import "../services"

// Settings > Keyboard: click it, then press keys. A drawn keyboard (same
// layout as the shortcut viewer) lights up every key that's held, any
// number at once; keys pressed at least once stay faintly marked. Keys are
// tracked by their physical code (evdev = nativeScanCode - 8), so left and
// right Shift/Ctrl/Alt are told apart. Keys not on the drawing (media,
// brightness...) are listed by name. Shortcuts niri itself handles (Super+…,
// Print) never reach a window, so they don't show.
FocusScope {
    id: root

    property var held: ({})        // evdev code -> true
    property var seen: ({})        // evdev code -> true
    property var extra: []         // names of held keys that aren't drawn
    property string typed: ""
    property int repeats: 0
    readonly property int heldCount: Object.keys(held).length

    implicitHeight: col.implicitHeight

    function reset() { held = {}; seen = {}; extra = []; typed = ""; repeats = 0; }

    // [evdev code, width in units, label]; 16 units per row. 0 = gap.
    readonly property var rows: [
        [[1, 1, "Esc"], [59, 1, "F1"], [60, 1, "F2"], [61, 1, "F3"], [62, 1, "F4"], [63, 1, "F5"], [64, 1, "F6"],
         [65, 1, "F7"], [66, 1, "F8"], [67, 1, "F9"], [68, 1, "F10"], [87, 1, "F11"], [88, 1, "F12"],
         [99, 1, "PrtSc"], [111, 1, "Del"], [102, 1, "Home"]],
        [[41, 1, "`"], [2, 1, "1"], [3, 1, "2"], [4, 1, "3"], [5, 1, "4"], [6, 1, "5"], [7, 1, "6"], [8, 1, "7"],
         [9, 1, "8"], [10, 1, "9"], [11, 1, "0"], [12, 1, "-"], [13, 1, "="], [14, 2, "Backspace"], [104, 1, "PgUp"]],
        [[15, 1.5, "Tab"], [16, 1, "Q"], [17, 1, "W"], [18, 1, "E"], [19, 1, "R"], [20, 1, "T"], [21, 1, "Y"],
         [22, 1, "U"], [23, 1, "I"], [24, 1, "O"], [25, 1, "P"], [26, 1, "["], [27, 1, "]"], [43, 1.5, "\\"],
         [109, 1, "PgDn"]],
        [[58, 1.75, "Caps"], [30, 1, "A"], [31, 1, "S"], [32, 1, "D"], [33, 1, "F"], [34, 1, "G"], [35, 1, "H"],
         [36, 1, "J"], [37, 1, "K"], [38, 1, "L"], [39, 1, ";"], [40, 1, "'"], [28, 2.25, "Enter"], [107, 1, "End"]],
        [[42, 2.25, "Shift"], [44, 1, "Z"], [45, 1, "X"], [46, 1, "C"], [47, 1, "V"], [48, 1, "B"], [49, 1, "N"],
         [50, 1, "M"], [51, 1, ","], [52, 1, "."], [53, 1, "/"], [54, 1.75, "Shift"], [103, 1, "↑"], [0, 1, ""]],
        [[29, 1.25, "Ctrl"], [125, 1.25, "Super"], [56, 1.25, "Alt"], [57, 6.25, ""], [100, 1, "Alt"],
         [97, 1, "Ctrl"], [127, 1, "Menu"], [105, 1, "←"], [108, 1, "↓"], [106, 1, "→"]],
    ]
    readonly property var drawn: {
        const s = {};
        for (const r of rows) for (const k of r) if (k[0]) s[k[0]] = true;
        return s;
    }
    // Names for keys that aren't drawn.
    function keyName(e) {
        const names = {};
        names[Qt.Key_VolumeUp] = "Volume up"; names[Qt.Key_VolumeDown] = "Volume down"; names[Qt.Key_VolumeMute] = "Mute";
        names[Qt.Key_MonBrightnessUp] = "Brightness up"; names[Qt.Key_MonBrightnessDown] = "Brightness down";
        names[Qt.Key_MediaPlay] = "Play"; names[Qt.Key_MediaPause] = "Pause"; names[Qt.Key_MediaTogglePlayPause] = "Play/Pause";
        names[Qt.Key_MediaNext] = "Next"; names[Qt.Key_MediaPrevious] = "Previous"; names[Qt.Key_Insert] = "Insert";
        names[Qt.Key_NumLock] = "Num Lock"; names[Qt.Key_ScrollLock] = "Scroll Lock"; names[Qt.Key_Pause] = "Pause/Break";
        names[Qt.Key_MicMute] = "Mic mute"; names[Qt.Key_Calculator] = "Calculator";
        return names[e.key] ?? (e.text && e.text.trim() ? e.text : `key ${e.nativeScanCode - 8}`);
    }

    function press(e) {
        const code = e.nativeScanCode - 8;
        if (e.isAutoRepeat) {
            repeats++;
        } else {
            const h = Object.assign({}, held); h[code] = true; held = h;
            const s = Object.assign({}, seen); s[code] = true; seen = s;
            if (!drawn[code]) extra = extra.filter(x => x.code !== code).concat([{ code, name: keyName(e) }]);
            repeats = 0;
        }
        if (e.key === Qt.Key_Backspace) typed = typed.slice(0, -1);
        else if (e.text && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            typed = (typed + e.text).slice(-60);
        e.accepted = true;
    }
    function release(e) {
        if (e.isAutoRepeat) { e.accepted = true; return; }
        const code = e.nativeScanCode - 8;
        const h = Object.assign({}, held); delete h[code]; held = h;
        extra = extra.filter(x => x.code !== code);
        e.accepted = true;
    }

    Column {
        id: col
        width: parent.width
        spacing: 10

        Rectangle {
            id: pad
            width: parent.width
            height: kb.height + 28
            radius: 16
            color: Colors.fixed.surfaceContainer
            border.width: catcher.activeFocus ? 2 : 0
            border.color: Colors.primary

            Item {
                id: catcher
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => root.press(e)
                Keys.onReleased: e => root.release(e)
                // Keys released while we weren't focused never arrive.
                onActiveFocusChanged: if (!activeFocus) { root.held = {}; root.extra = []; }
                Component.onCompleted: forceActiveFocus()   // listening as soon as the page opens
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: catcher.forceActiveFocus()
            }

            Item {
                id: kb
                x: 14; y: 14
                width: parent.width - 28
                readonly property real unit: width / 16
                readonly property real gap: 4
                readonly property real rowH: 38
                height: 28 + 5 * rowH + 5 * gap

                Repeater {
                    model: root.rows.length
                    delegate: Item {
                        id: kbRow
                        required property int index
                        readonly property var keys: root.rows[index]
                        y: index === 0 ? 0 : 28 + kb.gap + (index - 1) * (kb.rowH + kb.gap)
                        width: kb.width
                        height: index === 0 ? 28 : kb.rowH

                        Repeater {
                            model: kbRow.keys.length
                            delegate: Rectangle {
                                id: cap
                                required property int index
                                readonly property int code: kbRow.keys[index][0]
                                readonly property bool down: !!root.held[code]
                                readonly property bool tried: !!root.seen[code]
                                x: kbRow.keys.slice(0, index).reduce((a, k) => a + k[1], 0) * kb.unit
                                width: kbRow.keys[index][1] * kb.unit - kb.gap
                                height: kbRow.height
                                radius: 7
                                visible: code !== 0
                                color: down ? Colors.primary : tried ? Qt.alpha(Colors.primary, 0.18)
                                     : Qt.alpha(Colors.fixed.surfaceContainerHighest, 0.7)
                                border.width: 1
                                border.color: Qt.alpha(Colors.fixed.outlineVariant, 0.6)
                                scale: down ? 0.94 : 1
                                Behavior on scale { NumberAnimation { duration: 70 } }
                                Label {
                                    anchors.centerIn: parent
                                    text: kbRow.keys[cap.index][2]
                                    secondary: kbRow.index === 0 || text.length > 2
                                    font.weight: Font.DemiBold
                                    color: cap.down ? Colors.primaryText : Colors.fixed.surfaceText
                                }
                            }
                        }
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                visible: !catcher.activeFocus
                text: "Click here, then press keys"
                font.pixelSize: 15
                font.weight: Font.DemiBold
                Rectangle { z: -1; anchors.fill: parent; anchors.margins: -12; radius: 14; color: Qt.alpha(Colors.fixed.surface, 0.85) }
            }
        }

        // Typed text (for key repeat), and what's held right now.
        Rectangle {
            width: parent.width
            height: 44
            radius: 14
            color: Colors.fixed.surfaceContainerHigh
            Label {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.right: status.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideLeft
                font.pixelSize: 14
                text: root.typed || "Typed text shows here; hold a key to see it repeat"
                secondary: !root.typed
            }
            Label {
                id: status
                anchors.right: resetBtn.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                secondary: true
                font.features: { "tnum": 1 }
                text: {
                    const parts = [`${root.heldCount} held`];
                    if (root.repeats) parts.push(`${root.repeats} repeats`);
                    if (root.extra.length) parts.push(root.extra.map(x => x.name).join(" + "));
                    return parts.join("  ·  ");
                }
            }
            Rectangle {
                id: resetBtn
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 64; height: 32; radius: 16
                color: resetMouse.containsMouse ? Qt.alpha(Colors.fixed.surfaceText, 0.1) : "transparent"
                Label { anchors.centerIn: parent; text: "Reset" }
                MouseArea {
                    id: resetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.reset(); catcher.forceActiveFocus(); }
                }
            }
        }
    }
}
