import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import "../components"
import "../services"

// The emoji / symbols / clipboard panel (Super+. and Super+V), modelled
// on Windows' own: a small glass panel with tabs at the top, an emoji grid
// with group tabs along the bottom, clipboard entries as cards. State and
// data in services/Picker.qml.
//
// It's gone as soon as you're done: picking something, Esc, or a click
// anywhere outside closes it. Keys: Home / End (or Tab) switch tabs, type
// to search (names or :shortcodes:), arrows move, Shift+arrows jump a section, Enter types it, Shift+Enter only copies, Delete
// removes a clipboard entry. Left click types it, right click copies.
// Drag any empty spot to move the panel.
//
// Same surface model as the launcher: 1x1 while closed, full screen while
// open (the empty area catches outside clicks), niri blurs behind the card.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === Picker.output) ?? Quickshell.screens[0]
    readonly property bool shown: Picker.open || progress > 0
    readonly property int cols: 8
    readonly property string emojiFont: "Noto Color Emoji"

    screen: targetScreen
    anchors { top: true; left: true }
    implicitWidth: shown ? (targetScreen?.width ?? 1) : 1
    implicitHeight: shown ? (targetScreen?.height ?? 1) : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-picker"
    WlrLayershell.keyboardFocus: Picker.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real progress: Picker.open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: Picker.open ? 280 : 200
            easing.type: Picker.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    property string query: ""
    property int cursor: 0               // selected cell (emoji/symbols) or card (clipboard)

    Connections {
        target: Picker
        function onOpenChanged() { if (Picker.open) win.reset(); }
        function onTabChanged() { if (Picker.open) win.reset(); }
    }
    function reset() {
        search.text = "";
        cursor = 0;
        grid.positionViewAtBeginning();
        clipList.positionViewAtBeginning();
        search.forceActiveFocus();
    }

    // ---------- grid data: header rows + rows of up to 8 cells ----------
    // cells: flat list of { ch, name, row, col } for keyboard moves.
    readonly property var gridData: {
        const rows = [], cells = [];
        const addGroup = (title, items) => {
            if (!items.length) return;
            rows.push({ header: title, group: title });
            for (let i = 0; i < items.length; i += cols) {
                const r = rows.length;
                const chunk = items.slice(i, i + cols).map((x, c) => {
                    const cell = { ch: x.ch, name: x.name, codes: x.codes ?? [], row: r, col: c, index: cells.length };
                    cells.push(cell);
                    return cell;
                });
                rows.push({ cells: chunk, group: title });
            }
        };
        const q = query.trim().toLowerCase();
        if (Picker.tab === "emoji") {
            if (q) {
                // Name words, or a :shortcode: (colons optional).
                const sq = q.replace(/:/g, "");
                const words = sq.split(/\s+/);
                const score = x => x.codes.includes(sq) ? 3 : x.codes.some(c => c.startsWith(sq)) ? 2 : x.name.toLowerCase().startsWith(sq) ? 1 : 0;
                const hits = Picker.emojis.filter(x => words.every(w => (x.name + " " + x.uname).toLowerCase().includes(w)) || x.codes.some(c => c.includes(sq)))
                    .sort((a, b) => score(b) - score(a));
                addGroup("Results", hits.map(x => ({ ch: x.char, name: x.name, codes: x.codes })));
            } else {
                const known = {};
                for (const x of Picker.emojis) known[x.char] = x;
                addGroup("Recently used", Picker.recentList.filter(c => known[c]).map(c => ({ ch: c, name: known[c].name, codes: known[c].codes })));
                for (const g of Picker.groups)
                    addGroup(g.id, Picker.emojis.filter(x => x.group === g.id).map(x => ({ ch: x.char, name: x.name, codes: x.codes })));
            }
        } else if (Picker.tab === "symbols") {
            const named = {};
            for (const s of Picker.symbolSets) s.chars.forEach((c, i) => named[c] = named[c] ?? s.names[i]);
            if (q) {
                // A whole set when its title matches, else the chars whose names do.
                const words = q.split(/\s+/);
                const hits = [], seen = {};
                for (const s of Picker.symbolSets) s.chars.forEach((c, i) => {
                    const hay = s.name.toLowerCase() + " " + s.names[i];
                    if (!seen[c] && (c === q || words.every(w => hay.includes(w)))) { seen[c] = true; hits.push({ ch: c, name: s.names[i] }); }
                });
                addGroup("Results", hits);
            } else {
                addGroup("Recently used", Picker.recentList.filter(c => named[c]).map(c => ({ ch: c, name: named[c] })));
                for (const s of Picker.symbolSets) addGroup(s.name, s.chars.map((c, i) => ({ ch: c, name: s.names[i] })));
            }
        }
        return { rows, cells };
    }
    readonly property var cells: gridData.cells
    readonly property var current: cells[cursor] ?? null

    function moveCell(dx, dy) {
        if (!cells.length) return;
        if (dx) cursor = Math.max(0, Math.min(cells.length - 1, cursor + dx));
        if (dy) {
            const cur = cells[cursor];
            // Nearest cell in the next / previous row of cells.
            let r = cur.row + dy;
            while (r >= 0 && r < gridData.rows.length && !gridData.rows[r].cells) r += dy;
            const row = gridData.rows[r];
            if (row && row.cells) cursor = row.cells[Math.min(cur.col, row.cells.length - 1)].index;
        }
        grid.positionViewAtIndex(cells[cursor].row, ListView.Contain);
    }
    // Shift+arrows: to the first cell of the next / previous section.
    function jumpSection(dir) {
        const heads = gridData.rows.filter(r => r.header).map(r => r.header);
        if (!heads.length) return;
        const cur = current ? gridData.rows[current.row].group : heads[0];
        let i = heads.indexOf(cur) + dir;
        // Up from the middle of a section goes to its own start first.
        if (dir < 0 && current && cells.findIndex(c => gridData.rows[c.row].group === cur) !== cursor) i = heads.indexOf(cur);
        jumpTo(heads[Math.max(0, Math.min(heads.length - 1, i))]);
    }
    function pick(copyOnly) {
        if (Picker.tab === "clip") {
            const c = Picker.clips[cursor];
            if (!c) return;
            if (copyOnly) { Picker.hide(); Quickshell.execDetached(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist decode | wl-copy', "sh", c.id]); }
            else Picker.pasteClip(c.id);
            return;
        }
        if (!current) return;
        copyOnly ? Picker.copy(current.ch) : Picker.type(current.ch);
    }
    // The section of the highlighted cell (lights up its bottom tab).
    readonly property string curGroup: current ? (gridData.rows[current.row]?.group ?? "") : ""
    // Bottom section tabs for the current tab.
    readonly property var sectionTabs: [{ id: "Recently used", icon: "schedule" }].concat(
        Picker.tab === "emoji" ? Picker.groups : Picker.symbolSets.map(s => ({ id: s.name, icon: Picker.symbolIcons[s.name] ?? "category" })))
    readonly property real sectionW: Math.min(34, Math.floor((card.width - 16) / sectionTabs.length) - 2)
    function jumpTo(group) {
        const i = gridData.rows.findIndex(r => r.header === group);
        if (i >= 0) grid.positionViewAtIndex(i, ListView.Beginning);
        const c = cells.findIndex(c => gridData.rows[c.row].group === group);
        if (c >= 0) cursor = c;
    }

    // Click outside → close.
    MouseArea {
        anchors.fill: parent
        enabled: Picker.open
        onClicked: Picker.hide()
    }

    readonly property real scaleNow: 0.96 + 0.04 * progress
    readonly property bool blurOn: Picker.open && progress > 0.25
    Item {
        id: cardArea
        x: card.x + card.width * (1 - win.scaleNow) / 2
        y: card.y + card.height * (1 - win.scaleNow)
        width: card.width * win.scaleNow
        height: card.height * win.scaleNow
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: win.blurOn ? cardArea : null; radius: 22 }
        Region { width: 1; height: 1 }   // never empty (see DESIGN.md)
    }

    Item {
        id: card
        visible: win.shown
        width: 372
        height: 470
        // Centered low until you drag it somewhere; then it stays there.
        readonly property real maxX: (win.targetScreen?.width ?? 1280) - width
        readonly property real maxY: (win.targetScreen?.height ?? 800) - height
        x: isNaN(Picker.posX) ? Math.round(maxX / 2) : Math.max(0, Math.min(maxX, Picker.posX))
        y: isNaN(Picker.posY) ? Math.round(maxY * 0.62) : Math.max(0, Math.min(maxY, Picker.posY))
        opacity: Math.min(1, win.progress * 2)
        // Rises slightly into place.
        transform: Scale { origin.x: card.width / 2; origin.y: card.height; xScale: win.scaleNow; yScale: win.scaleNow }

        // Swallows clicks inside, and drags the panel by any empty spot.
        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor
            property point grab
            onPressed: m => grab = Qt.point(m.x, m.y)
            onPositionChanged: m => {
                if (!pressed) return;
                Picker.posX = card.x + m.x - grab.x;
                Picker.posY = card.y + m.y - grab.y;
            }
        }

        Glass { anchors.fill: parent; radius: 22 }

        // ---------- tabs (drag the panel by the empty strip beside them) ----------
        Row {
            id: tabs
            x: 10; y: 10
            spacing: 4
            Repeater {
                model: Picker.tabs
                delegate: Rectangle {
                    id: tabBtn
                    required property var modelData
                    readonly property bool on: Picker.tab === modelData[0]
                    width: 40; height: 34
                    radius: 12
                    color: tabMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.08) : "transparent"
                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: tabBtn.modelData[1]
                        size: 20
                        fill: tabBtn.on ? 1 : 0
                        animateFill: false
                        color: tabBtn.on ? Colors.surfaceText : Colors.surfaceVariantText
                    }
                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Picker.setTab(tabBtn.modelData[0])
                    }
                }
            }
        }
        // One underline that slides to the current tab, like Windows.
        SlidingUnderline {
            visible: win.shown
            center: tabs.x + Picker.tabs.findIndex(t => t[0] === Picker.tab) * (40 + tabs.spacing) + 20
            y: tabs.y + 34 - height
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 10
            width: 34; height: 34; radius: 12
            color: closeMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.08) : "transparent"
            MaterialIcon { anchors.centerIn: parent; icon: "close"; size: 18; color: Colors.surfaceVariantText }
            MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Picker.hide() }
        }

        // ---------- search (emoji / symbols) ----------
        Rectangle {
            id: searchBox
            x: 12; y: 54
            width: card.width - 24
            height: 36
            radius: 18
            // Hidden on the clipboard tab but still there: it holds the
            // keyboard focus for every tab (an invisible item can't).
            opacity: Picker.tab !== "clip" ? 1 : 0
            color: Qt.alpha(Colors.surfaceContainerHighest, 0.7)
            border.width: search.activeFocus && Picker.tab !== "clip" ? 1 : 0
            border.color: Qt.alpha(Colors.primary, 0.6)

            MaterialIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; icon: "search"; size: 18; color: Colors.surfaceVariantText }
            TextInput {
                id: search
                x: 38
                width: parent.width - 50
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.surfaceText
                selectionColor: Qt.alpha(Colors.primary, 0.4)
                font.family: Theme.font
                font.pixelSize: 13
                clip: true
                onTextChanged: { win.query = text; win.cursor = 0; grid.positionViewAtBeginning(); }
                Label {
                    visible: !search.text
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    color: Colors.surfaceVariantText
                    text: Picker.tab === "emoji" ? "Search emoji or :shortcode:" : "Search symbols (sqrt, integral, arrow…)"
                }

                Keys.onPressed: e => {
                    const shift = e.modifiers & Qt.ShiftModifier;
                    const clip = Picker.tab === "clip";
                    if (e.key === Qt.Key_Escape) Picker.hide();
                    else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) Picker.cycle(e.key === Qt.Key_Backtab ? -1 : 1);
                    // Home / End switch tabs; the arrows move in the grid.
                    else if (e.key === Qt.Key_Home || e.key === Qt.Key_End) Picker.cycle(e.key === Qt.Key_Home ? -1 : 1);
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.pick(shift);
                    else if (!clip && shift && (e.key === Qt.Key_Down || e.key === Qt.Key_Right)) win.jumpSection(1);
                    else if (!clip && shift && (e.key === Qt.Key_Up || e.key === Qt.Key_Left)) win.jumpSection(-1);
                    else if (clip && e.key === Qt.Key_Down) { win.cursor = Math.min(Picker.clips.length - 1, win.cursor + 1); clipList.positionViewAtIndex(win.cursor, ListView.Contain); }
                    else if (clip && e.key === Qt.Key_Up) { win.cursor = Math.max(0, win.cursor - 1); clipList.positionViewAtIndex(win.cursor, ListView.Contain); }
                    else if (clip && e.key === Qt.Key_Delete) { const c = Picker.clips[win.cursor]; if (c) Picker.deleteClip(c.id); win.cursor = Math.min(win.cursor, Picker.clips.length - 1); }
                    else if (!clip && e.key === Qt.Key_Right) win.moveCell(1, 0);
                    else if (!clip && e.key === Qt.Key_Left) win.moveCell(-1, 0);
                    else if (!clip && e.key === Qt.Key_Down) win.moveCell(0, 1);
                    else if (!clip && e.key === Qt.Key_Up) win.moveCell(0, -1);
                    else return;
                    e.accepted = true;
                }
            }
        }

        // ---------- emoji / symbols grid ----------
        ListView {
            id: grid
            visible: Picker.tab !== "clip"
            x: 8
            y: searchBox.y + searchBox.height + 8
            width: card.width - 16
            height: footer.y - y - 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: win.gridData.rows
            readonly property real cell: width / win.cols

            delegate: Item {
                id: gRow
                required property var modelData
                width: grid.width
                height: modelData.header ? 28 : grid.cell

                Label {
                    visible: !!gRow.modelData.header
                    x: 6
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    secondary: true
                    font.weight: Font.DemiBold
                    text: gRow.modelData.header ?? ""
                }
                Repeater {
                    model: gRow.modelData.cells ?? []
                    delegate: Rectangle {
                        id: cellItem
                        required property var modelData
                        readonly property bool sel: win.cursor === modelData.index
                        x: modelData.col * grid.cell + 2
                        y: 2
                        width: grid.cell - 4
                        height: grid.cell - 4
                        radius: 10
                        color: sel ? Qt.alpha(Colors.secondaryContainer, 0.95)
                             : cellMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.10) : "transparent"
                        // Emoji are drawn at twice the size and scaled down: at
                        // fractional display scales Qt draws small Noto flags
                        // shrunken and off-center, big ones come out right.
                        Text {
                            readonly property bool emoji: Picker.tab === "emoji"
                            anchors.centerIn: parent
                            text: cellItem.modelData.ch
                            font.family: emoji ? win.emojiFont : Theme.font
                            font.pixelSize: emoji ? 52 : 20
                            scale: emoji ? 0.5 : 1
                            color: Colors.surfaceText
                        }
                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: win.cursor = cellItem.modelData.index
                            // Left click types it into the focused field, right click copies.
                            onClicked: m => { win.cursor = cellItem.modelData.index; win.pick(m.button === Qt.RightButton || (m.modifiers & Qt.ShiftModifier)); }
                        }
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                visible: grid.count === 0
                secondary: true
                text: Picker.tab === "emoji" && !Picker.hasEmojiData ? "Emoji names need unicode-emoji (dnf)" : "Nothing found"
            }
        }

        // Name of the selected emoji / symbol.
        Item {
            id: footer
            visible: Picker.tab !== "clip"
            x: 14
            y: card.height - 44 - 30
            width: card.width - 28
            height: 26
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - code.implicitWidth - 12
                elide: Text.ElideRight
                text: !win.current?.name ? "" : win.current.name.charAt(0).toUpperCase() + win.current.name.slice(1)
            }
            // Code points, without the invisible emoji-style selector. Long
            // sequences (families, flags, professions: several emoji glued
            // with zero-width joiners) show the first and how many more.
            Label {
                id: code
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                secondary: true
                font.family: "monospace"
                text: {
                    if (!win.current) return "";
                    // Walk by code point (this engine's Array.from splits surrogate pairs).
                    const ch = win.current.ch, cps = [];
                    for (let i = 0; i < ch.length; ) {
                        const n = ch.codePointAt(i);
                        i += n > 0xFFFF ? 2 : 1;
                        if (n !== 0xFE0F) cps.push("U+" + n.toString(16).toUpperCase().padStart(4, "0"));
                    }
                    return cps.length <= 2 ? cps.join(" ") : cps[0] + " +" + (cps.length - 1);
                }
            }
        }

        // Section tabs along the bottom (emoji and symbols).
        Row {
            id: groupBar
            visible: Picker.tab !== "clip"
            anchors.horizontalCenter: parent.horizontalCenter
            y: card.height - 44
            spacing: 2
            Repeater {
                model: win.sectionTabs
                delegate: Rectangle {
                    id: gBtn
                    required property var modelData
                    readonly property bool on: win.curGroup === modelData.id
                    width: win.sectionW; height: 34; radius: 10
                    color: gMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.08) : "transparent"
                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: gBtn.modelData.icon
                        size: 18
                        fill: gBtn.on ? 1 : 0
                        animateFill: false
                        color: gBtn.on ? Colors.primary : Colors.surfaceVariantText
                    }
                    MouseArea {
                        id: gMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { search.text = ""; win.jumpTo(gBtn.modelData.id); }
                    }
                }
            }
        }

        SlidingUnderline {
            visible: groupBar.visible && win.shown
            readonly property int i: win.sectionTabs.findIndex(g => g.id === win.curGroup)
            center: groupBar.x + Math.max(0, i) * (win.sectionW + groupBar.spacing) + win.sectionW / 2
            y: groupBar.y + 34 - height
            size: 12
            opacity: i >= 0 ? 1 : 0
        }

        // ---------- clipboard ----------
        Item {
            visible: Picker.tab === "clip"
            x: 12; y: 54
            width: card.width - 24
            height: card.height - y - 12

            Label { y: 6; text: "Clipboard history" }
            Rectangle {
                anchors.right: parent.right
                width: clearText.implicitWidth + 20
                height: 28; radius: 14
                visible: Picker.clips.length > 0
                color: clearMouse.containsMouse ? Qt.alpha(Colors.surfaceText, 0.10) : "transparent"
                Label { id: clearText; anchors.centerIn: parent; text: "Clear all"; color: Colors.primary }
                MouseArea { id: clearMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Picker.clearClips() }
            }

            ListView {
                id: clipList
                y: 38
                width: parent.width
                height: parent.height - y
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                model: Picker.clips

                delegate: Rectangle {
                    id: clipCard
                    required property var modelData
                    required property int index
                    readonly property bool sel: win.cursor === index
                    width: clipList.width
                    height: (modelData.image ? 120 : Math.min(84, clipText.implicitHeight)) + 24
                    radius: 14
                    color: Qt.alpha(Colors.surfaceContainerHigh, cardMouse.containsMouse || sel ? 0.95 : 0.7)
                    border.width: sel ? 1.5 : 0
                    border.color: Colors.primary
                    Behavior on color { ColorAnimation { duration: 110 } }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: win.cursor = clipCard.index
                        onClicked: m => { win.cursor = clipCard.index; win.pick(m.modifiers & Qt.ShiftModifier); }
                    }

                    Text {
                        id: clipText
                        visible: !clipCard.modelData.image
                        x: 14; y: 12
                        width: parent.width - 56
                        text: clipCard.modelData.text
                        color: Colors.surfaceText
                        font.family: Theme.font
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Image {
                        id: clipImg
                        visible: !!clipCard.modelData.image
                        x: 12; y: 12
                        width: parent.width - 56
                        height: 120
                        source: clipCard.modelData.image ? "file://" + clipCard.modelData.image : ""
                        fillMode: Image.PreserveAspectFit
                        horizontalAlignment: Image.AlignLeft
                        asynchronous: true
                        sourceSize.height: 240
                        cache: false
                    }

                    // Delete (on hover / selected).
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: 8
                        width: 30; height: 30; radius: 10
                        visible: cardMouse.containsMouse || delMouse.containsMouse || clipCard.sel
                        color: delMouse.containsMouse ? Qt.alpha(Colors.error, 0.18) : "transparent"
                        MaterialIcon { anchors.centerIn: parent; icon: "delete"; size: 17; color: delMouse.containsMouse ? Colors.error : Colors.surfaceVariantText }
                        MouseArea {
                            id: delMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Picker.deleteClip(clipCard.modelData.id)
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: clipList.count === 0
                    spacing: 6
                    MaterialIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: "content_paste"; size: 32; color: Colors.outline }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        secondary: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Picker.hasCliphist ? "Nothing copied yet" : "Clipboard history needs cliphist (dnf)"
                    }
                }
            }
        }
    }
}
