import Quickshell
import Quickshell.Wayland
import QtQuick
import "../components"
import "../services"

// The shortcut viewer (Super+/): a search bar, the list, and a keyboard
// colored by what each key does. Data in services/Shortcuts.qml.
//
// Hold (or click) Super / Ctrl / Alt / Shift / Caps and the search bar and
// keyboard switch to that layer: colored keys are taken, plain keys are
// free. Hover a key to list what it does. Ctrl/Alt + a key looks that combo
// up. Super combos still run (niri handles them before we see them), so
// press only the modifiers for those. A Super tap is ignored here.
//
// Same surface model as the launcher: 1x1 while closed, full screen while
// open (a click outside closes), blur from niri behind the card.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === Shortcuts.output) ?? Quickshell.screens[0]
    readonly property bool shown: Shortcuts.open || progress > 0

    screen: targetScreen
    anchors { top: true; left: true }
    implicitWidth: shown ? (targetScreen?.width ?? 1) : 1
    implicitHeight: shown ? (targetScreen?.height ?? 1) : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-keys"
    WlrLayershell.keyboardFocus: Shortcuts.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real progress: Shortcuts.open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: Shortcuts.open ? 300 : 200
            easing.type: Shortcuts.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    // ---------- state ----------
    property string query: ""
    property string hoverKey: ""
    property string lookupKey: ""      // Ctrl/Alt + key pressed in here
    property string catFilter: ""
    property var qtMods: []            // fallback when keyd isn't readable
    readonly property var mods: Shortcuts.modOrder.filter(m => Shortcuts.activeMods.includes(m) || qtMods.includes(m))
    readonly property string focusKey: lookupKey || hoverKey

    Connections {
        target: Shortcuts
        function onOpenChanged() {
            if (!Shortcuts.open) return;
            input.text = "";
            win.hoverKey = "";
            win.lookupKey = "";
            win.catFilter = "";
            win.qtMods = [];
            input.forceActiveFocus();
        }
    }
    Timer { id: lookupClear; interval: 2500; onTriggered: win.lookupKey = "" }

    readonly property var catOrder: Shortcuts.categories.map(c => c.id)
    readonly property var shown_: {
        const q = query.trim().toLowerCase().split(/\s+/).filter(w => w);
        const m = mods.join("+");
        const out = Shortcuts.entries.filter(x => {
            if (mods.length && x.mods.join("+") !== m) return false;
            if (focusKey && x.key !== focusKey) return false;
            if (catFilter && x.cat !== catFilter) return false;
            if (!q.length) return true;
            const hay = `${x.title} ${Shortcuts.comboText(x)} ${Shortcuts.category(x.cat).name} ${x.source}`.toLowerCase();
            return q.every(w => hay.includes(w));
        });
        out.sort((a, b) => catOrder.indexOf(a.cat) - catOrder.indexOf(b.cat)
                           || a.mods.length - b.mods.length
                           || a.mods.join().localeCompare(b.mods.join())
                           || a.key.localeCompare(b.key, undefined, { numeric: true }));
        return out;
    }

    // The list: a header row before each category.
    readonly property var listRows: {
        const out = [];
        let last = "";
        for (const x of shown_) {
            if (x.cat !== last) { out.push({ header: true, cat: x.cat }); last = x.cat; }
            out.push({ header: false, cat: x.cat, e: x });
        }
        return out;
    }

    // ---------- keyboard layout (units; 16 wide) ----------
    // [id, width]; ids are Shortcuts' key ids. Modifier keys carry the
    // modifier they stand for.
    readonly property var rows: [
        [["escape", 1], ["f1", 1], ["f2", 1], ["f3", 1], ["f4", 1], ["f5", 1], ["f6", 1], ["f7", 1], ["f8", 1],
         ["f9", 1], ["f10", 1], ["f11", 1], ["f12", 1], ["print", 1], ["delete", 1], ["home", 1]],
        [["grave", 1], ["1", 1], ["2", 1], ["3", 1], ["4", 1], ["5", 1], ["6", 1], ["7", 1], ["8", 1], ["9", 1],
         ["0", 1], ["minus", 1], ["equal", 1], ["backspace", 2], ["page_up", 1]],
        [["tab", 1.5], ["q", 1], ["w", 1], ["e", 1], ["r", 1], ["t", 1], ["y", 1], ["u", 1], ["i", 1], ["o", 1],
         ["p", 1], ["bracketleft", 1], ["bracketright", 1], ["backslash", 1.5], ["page_down", 1]],
        [["caps_lock", 1.75], ["a", 1], ["s", 1], ["d", 1], ["f", 1], ["g", 1], ["h", 1], ["j", 1], ["k", 1],
         ["l", 1], ["semicolon", 1], ["apostrophe", 1], ["return", 2.25], ["end", 1]],
        [["shift", 2.25], ["z", 1], ["x", 1], ["c", 1], ["v", 1], ["b", 1], ["n", 1], ["m", 1], ["comma", 1],
         ["period", 1], ["slash", 1], ["shift_r", 1.75], ["up", 1], ["blank", 1]],
        [["ctrl", 1.25], ["super", 1.25], ["alt", 1.25], ["space", 6.25], ["alt_r", 1], ["ctrl_r", 1],
         ["blank", 1], ["left", 1], ["down", 1], ["right", 1]],
    ]
    readonly property var modOfKey: ({ ctrl: "ctrl", ctrl_r: "ctrl", super: "super", alt: "alt", alt_r: "alt",
                                       shift: "shift", shift_r: "shift", caps_lock: "caps" })

    // Qt key → our key id (for Ctrl/Alt lookups).
    function keyId(e) {
        const k = e.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k).toLowerCase();
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k);
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "f" + (k - Qt.Key_F1 + 1);
        const map = {};
        map[Qt.Key_Left] = "left"; map[Qt.Key_Right] = "right"; map[Qt.Key_Up] = "up"; map[Qt.Key_Down] = "down";
        map[Qt.Key_Home] = "home"; map[Qt.Key_End] = "end"; map[Qt.Key_PageUp] = "page_up"; map[Qt.Key_PageDown] = "page_down";
        map[Qt.Key_Tab] = "tab"; map[Qt.Key_Backtab] = "tab"; map[Qt.Key_Return] = "return"; map[Qt.Key_Enter] = "return";
        map[Qt.Key_Backspace] = "backspace"; map[Qt.Key_Delete] = "delete"; map[Qt.Key_Space] = "space";
        map[Qt.Key_Minus] = "minus"; map[Qt.Key_Equal] = "equal"; map[Qt.Key_Plus] = "equal";
        map[Qt.Key_Slash] = "slash"; map[Qt.Key_Question] = "slash"; map[Qt.Key_Comma] = "comma"; map[Qt.Key_Less] = "comma";
        map[Qt.Key_Period] = "period"; map[Qt.Key_Greater] = "period"; map[Qt.Key_Semicolon] = "semicolon";
        map[Qt.Key_Apostrophe] = "apostrophe"; map[Qt.Key_BracketLeft] = "bracketleft";
        map[Qt.Key_BracketRight] = "bracketright"; map[Qt.Key_Backslash] = "backslash"; map[Qt.Key_QuoteLeft] = "grave";
        map[Qt.Key_Print] = "print"; map[Qt.Key_Escape] = "escape";
        return map[k] ?? "";
    }
    function qtMod(k) {
        return k === Qt.Key_Shift ? "shift" : k === Qt.Key_Control ? "ctrl" : k === Qt.Key_Alt ? "alt"
             : (k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R) ? "super" : "";
    }

    // Click outside → close.
    MouseArea {
        anchors.fill: parent
        enabled: Shortcuts.open
        onClicked: Shortcuts.hide()
    }

    readonly property real scaleNow: 0.97 + 0.03 * progress
    readonly property bool blurOn: Shortcuts.open && progress > 0.25
    Item {
        id: cardArea
        x: card.x + card.width * (1 - win.scaleNow) / 2
        y: card.y + card.height * (1 - win.scaleNow) / 2
        width: card.width * win.scaleNow
        height: card.height * win.scaleNow
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: win.blurOn ? cardArea : null; radius: 26 }
        Region { width: 1; height: 1 }   // never empty (see DESIGN.md)
    }

    Item {
        id: card
        visible: win.shown
        width: Math.min(1060, (win.targetScreen?.width ?? 1200) - 80)
        height: col.implicitHeight + 32
        x: Math.round(((win.targetScreen?.width ?? 1280) - width) / 2)
        y: Math.round(((win.targetScreen?.height ?? 800) - height) / 2)
        opacity: Math.min(1, win.progress * 2)
        transform: Scale { origin.x: card.width / 2; origin.y: card.height / 2; xScale: win.scaleNow; yScale: win.scaleNow }

        MouseArea { anchors.fill: parent }   // swallow clicks inside

        Glass { anchors.fill: parent; radius: 26; tintOpacity: 0.88 }

        Column {
            id: col
            x: 16; y: 16
            width: card.width - 32
            spacing: 12

            // ---------- search bar ----------
            Rectangle {
                width: parent.width
                height: 44
                radius: 22
                color: Qt.alpha(Colors.surfaceContainerHigh, Theme.glassTileOpacity)

                Row {
                    id: lead
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "keyboard"
                        size: 20
                        color: Colors.surfaceVariantText
                    }
                    Item { width: 2; height: 1 }
                    // Held / latched modifiers, as a combo prefix.
                    Repeater {
                        model: win.mods
                        delegate: Row {
                            required property string modelData
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: modText.implicitWidth + 16
                                height: 26
                                radius: 8
                                color: Colors.primary
                                Label { id: modText; anchors.centerIn: parent; color: Colors.primaryText; text: Shortcuts.modLabel[parent.parent.modelData] }
                            }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: "+"; secondary: true }
                        }
                    }
                }

                TextInput {
                    id: input
                    anchors.left: lead.right
                    anchors.leftMargin: 8
                    anchors.right: stats.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Colors.surfaceText
                    selectionColor: Qt.alpha(Colors.primary, 0.4)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 2
                    clip: true
                    onTextChanged: { win.query = text; win.lookupKey = ""; }

                    Label {
                        visible: !input.text
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Theme.fontSize + 2
                        font.weight: Font.Normal
                        color: Colors.surfaceVariantText
                        text: win.mods.length ? "the rest of the combo…" : "Search, or hold Super, Ctrl, Alt, Shift or Caps"
                    }

                    Keys.onPressed: e => {
                        const m = win.qtMod(e.key);
                        if (m) {
                            if (!win.qtMods.includes(m)) win.qtMods = win.qtMods.concat([m]);
                            e.accepted = true;
                            return;
                        }
                        if (e.key === Qt.Key_Escape) {
                            if (input.text || win.catFilter || Object.keys(Shortcuts.latched).length || win.lookupKey) {
                                input.text = "";
                                win.catFilter = "";
                                win.lookupKey = "";
                                Shortcuts.latched = {};
                            } else Shortcuts.hide();
                            e.accepted = true;
                            return;
                        }
                        // Ctrl / Alt + key: look that combo up instead of typing.
                        if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) {
                            const id = win.keyId(e);
                            if (id) { win.lookupKey = id; lookupClear.restart(); }
                            e.accepted = true;
                            return;
                        }
                        if (e.key === Qt.Key_Down) { list.flick(0, -900); e.accepted = true; }
                        else if (e.key === Qt.Key_Up) { list.flick(0, 900); e.accepted = true; }
                    }
                    Keys.onReleased: e => {
                        const m = win.qtMod(e.key);
                        if (m) win.qtMods = win.qtMods.filter(x => x !== m);
                    }
                }

                Label {
                    id: stats
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    secondary: true
                    font.features: { "tnum": 1 }
                    text: {
                        const n = win.shown_.length;
                        let s = `${n} shortcut${n === 1 ? "" : "s"}`;
                        if (win.mods.length) s += ` · ${keyboard.freeCount} keys free`;
                        return s;
                    }
                }
            }

            // ---------- list ----------
            ListView {
                id: list
                width: parent.width
                height: 300
                clip: true
                model: win.listRows
                currentIndex: -1
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var e: modelData.e
                    width: list.width
                    height: modelData.header ? 30 : 34

                    // Category header.
                    Row {
                        visible: row.modelData.header
                        x: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        spacing: 8
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8; radius: 4
                            color: Shortcuts.category(row.modelData.cat).color
                        }
                        Label {
                            secondary: true
                            font.weight: Font.DemiBold
                            text: Shortcuts.category(row.modelData.cat).name
                        }
                    }

                    // Shortcut.
                    Rectangle {
                        visible: !row.modelData.header
                        anchors.fill: parent
                        radius: 10
                        color: rowMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.08) : "transparent"
                        MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true }

                        Label {
                            x: 26
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - combo.width - 60
                            text: row.e?.title ?? ""
                            color: row.e?.cat === "inapp" ? Colors.surfaceVariantText : Colors.surfaceText
                        }
                        Row {
                            id: combo
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Repeater {
                                model: row.e ? Shortcuts.comboText(row.e).split("+") : []
                                delegate: Rectangle {
                                    required property string modelData
                                    width: Math.max(24, capText.implicitWidth + 12)
                                    height: 22
                                    radius: 6
                                    color: Qt.alpha(Colors.surfaceContainerHighest, 0.9)
                                    border.width: 1
                                    border.color: Qt.alpha(Colors.outlineVariant, 0.6)
                                    Label { id: capText; anchors.centerIn: parent; secondary: true; color: Colors.surfaceText; text: parent.modelData }
                                }
                            }
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    secondary: true
                    text: win.mods.length ? `Nothing on ${win.mods.map(m => Shortcuts.modLabel[m]).join("+")}${win.focusKey ? "+" + Shortcuts.keyLabel(win.focusKey) : ""}: it's free`
                                          : "No shortcuts match"
                }
            }

            // ---------- keyboard ----------
            Item {
                id: keyboard
                width: parent.width
                readonly property real unit: width / 16
                readonly property real gap: 5
                readonly property real rowH: 50
                height: 34 + 5 * rowH + 5 * gap

                readonly property int freeCount: {
                    let n = 0;
                    for (const r of win.rows) for (const [id] of r) {
                        if (id === "blank" || win.modOfKey[id]) continue;
                        if (!Shortcuts.at(win.mods, id).length) n++;
                    }
                    return n;
                }

                Repeater {
                    model: win.rows.length
                    delegate: Item {
                        id: kbRow
                        required property int index
                        readonly property var keys: win.rows[index]
                        y: index === 0 ? 0 : 34 + keyboard.gap + (index - 1) * (keyboard.rowH + keyboard.gap)
                        width: keyboard.width
                        height: index === 0 ? 34 : keyboard.rowH

                        Repeater {
                            model: kbRow.keys.length
                            delegate: Rectangle {
                                id: keycap
                                required property int index
                                readonly property string kid: kbRow.keys[index][0]
                                readonly property real units: kbRow.keys[index][1]
                                readonly property string modName: win.modOfKey[kid] ?? ""
                                readonly property bool modOn: modName !== "" && win.mods.includes(modName)
                                readonly property var here: modName || kid === "blank" ? [] : Shortcuts.at(win.mods, kid)
                                readonly property var bound: here[0] ?? null
                                readonly property var anyUse: !win.mods.length && !bound ? Shortcuts.anyLayer[kid] ?? null : null
                                readonly property color catColor: bound ? Shortcuts.category(bound.cat).color
                                                                : anyUse ? Shortcuts.category(anyUse.cat).color : "transparent"
                                readonly property bool isFocus: win.focusKey === kid

                                x: kbRow.keys.slice(0, index).reduce((a, k) => a + k[1], 0) * keyboard.unit
                                width: units * keyboard.unit - keyboard.gap
                                height: kbRow.height
                                radius: 8
                                visible: kid !== "blank"
                                color: modOn ? Colors.primary
                                     : bound ? (bound.cat === "inapp" ? Qt.alpha(catColor, 0.28) : catColor)
                                     : anyUse ? Qt.alpha(catColor, 0.22)
                                     : Qt.alpha(Colors.surfaceContainerHighest, 0.55)
                                border.width: isFocus ? 2 : 1
                                border.color: isFocus ? Colors.surfaceText : Qt.alpha(Colors.outlineVariant, 0.5)
                                Behavior on color { ColorAnimation { duration: 140 } }

                                readonly property bool darkText: modOn || (bound && bound.cat !== "inapp")
                                readonly property color ink: modOn ? Colors.primaryText : darkText ? "#16181c" : Colors.surfaceText

                                Label {
                                    x: 6; y: 3
                                    width: parent.width - 12
                                    secondary: true
                                    font.weight: Font.DemiBold
                                    color: keycap.ink
                                    text: keycap.modName === "caps" ? "Caps" : Shortcuts.keyLabel(keycap.kid.replace(/_r$/, ""))
                                }
                                // What it does in this layer (shown once a layer is picked).
                                Text {
                                    visible: keycap.bound !== null && kbRow.index > 0 && (win.mods.length > 0 || keycap.bound.mods.length === 0)
                                    x: 6
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    width: parent.width - 10
                                    text: keycap.bound ? Shortcuts.shortTitle(keycap.bound).replace(/\+/g, "+\u200b") : ""   // wrap after "+"
                                    color: keycap.ink
                                    opacity: 0.85
                                    font.family: Theme.font
                                    font.pixelSize: 9
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    lineHeight: 0.9
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: keycap.modName ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onEntered: if (!keycap.modName) win.hoverKey = keycap.kid
                                    onExited: if (win.hoverKey === keycap.kid) win.hoverKey = ""
                                    onClicked: if (keycap.modName) Shortcuts.toggleLatch(keycap.modName)
                                }
                            }
                        }
                    }
                }
            }

            // ---------- legend ----------
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: Shortcuts.categories
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool on: win.catFilter === modelData.id
                        width: chipRow.implicitWidth + 18
                        height: 24
                        radius: 12
                        color: on ? Qt.alpha(modelData.color, 0.25) : chipMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.08) : "transparent"
                        border.width: on ? 1 : 0
                        border.color: modelData.color
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: chip.modelData.color }
                            Label { secondary: true; text: chip.modelData.name }
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.catFilter = chip.on ? "" : chip.modelData.id
                        }
                    }
                }
            }
        }
    }
}
