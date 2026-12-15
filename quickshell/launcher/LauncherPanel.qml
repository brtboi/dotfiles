import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../components"
import "../services"

// The launcher: a liquid-glass search pill near the top third of the
// screen, with results in a glass card under it. State and search live in
// services/Launcher.qml.
//
// Same surface model as the other panels: mapped at 1x1 while closed,
// full screen while open (so a click anywhere outside closes it), all
// motion in QML. Blur is niri's, live the whole time, even while animating:
// the surface asks niri to blur just the pill and card areas
// (BackgroundEffect, ext-background-effect), and those areas follow the
// animation. Saturation / non-xray: layer-rule "quickshell-launcher".
//
// Super+V opens it on clipboard history, Super+. on emoji (":" first too):
// Enter pastes / types into the window you were in, Shift+Enter only
// copies, Delete removes a clipboard entry.
//
// Keys: type to search; "/" first = files, "?" first = web (Backspace on
// an empty field goes back to apps). Up/Down (or Ctrl+K/J, Tab) select,
// Enter opens, Shift+Enter shows a file in its folder, Esc closes.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === Launcher.output) ?? Quickshell.screens[0]
    readonly property bool shown: Launcher.open || progress > 0
    readonly property int pillHeight: 56
    readonly property int pillRadius: 28
    readonly property int rowHeight: 52
    readonly property int maxRows: 7
    readonly property int cardPad: 8

    screen: targetScreen
    anchors { top: true; left: true }
    implicitWidth: shown ? (targetScreen?.width ?? 1) : 1
    implicitHeight: shown ? (targetScreen?.height ?? 1) : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: Launcher.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    visible: true

    property real progress: Launcher.open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: Launcher.open ? 300 : 200
            easing.type: Launcher.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    Connections {
        target: Launcher
        function onOpenChanged() {
            if (Launcher.open) {
                input.text = "";
                list.currentIndex = 0;
                pillFilm.capture();
                input.forceActiveFocus();
            }
        }
        function onSearchRequested(text) { Launcher.mode = "apps"; input.text = text; }
        function onModeChanged() { list.currentIndex = 0; }
        function onResultsChanged() { list.currentIndex = 0; list.positionViewAtBeginning(); }
    }

    function activate(i, reveal) {
        const r = Launcher.results[i];
        if (!r) return;
        if (reveal && r.reveal) { r.reveal(); Launcher.hide(); return; }
        if (r.run() === false) return;   // stays open (e.g. switched mode)
        Launcher.hide();
    }

    // Click outside → close.
    MouseArea {
        anchors.fill: parent
        enabled: Launcher.open
        onClicked: Launcher.hide()
    }


    // niri blurs exactly these areas behind us. Region only follows its
    // item's own geometry, not an animated parent, so these stand-ins
    // compute where the pill and card are on screen right now (the stack
    // scales in from its top centre). The blur waits until the content is
    // half faded in, and goes as soon as it starts closing.
    readonly property real scaleNow: 0.97 + 0.03 * progress
    readonly property bool blurOn: Launcher.open && progress > 0.25
    Item {
        id: pillArea
        x: stack.x + stack.width * (1 - win.scaleNow) / 2
        y: stack.y
        width: stack.width * win.scaleNow
        height: win.pillHeight * win.scaleNow
    }
    Item {
        id: cardArea
        x: pillArea.x
        y: stack.y + card.y * win.scaleNow
        width: pillArea.width
        height: card.height * win.scaleNow
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: win.blurOn ? pillArea : null; radius: win.pillRadius }
        Region { item: win.blurOn && card.height > 0 ? cardArea : null; radius: 22 }
        // Never empty: niri treats an empty blur region as the whole
        // surface and saturates the entire screen, so keep 1x1 px.
        Region { width: 1; height: 1 }
    }

    Item {
        id: stack
        visible: win.shown
        width: 640
        height: card.y + card.height
        x: Math.round(((win.targetScreen?.width ?? 1280) - width) / 2)
        y: Math.round((win.targetScreen?.height ?? 800) * 0.22)
        opacity: Math.min(1, win.progress * 2)
        // Grows in slightly from above; whole pixels so text stays crisp.
        transform: [
            Scale { origin.x: stack.width / 2; origin.y: 0; xScale: 0.97 + 0.03 * win.progress; yScale: xScale }
        ]

        MouseArea { anchors.fill: parent }   // swallow clicks inside

        // ---------- search pill ----------
        Item {
            id: pill
            width: parent.width
            height: win.pillHeight

            Glass {
                id: pillGlass
                anchors.fill: parent
                radius: win.pillRadius
                tintOpacity: 0
                border.width: 0
            }


            // Even grey film over the whole pill when the background behind it
            // is mostly light (decided from a snapshot on open; niri's blur
            // under it stays live).
            BrightnessFilm {
                id: pillFilm
                anchors.fill: parent
                screen: win.targetScreen
                area: Qt.rect(stack.x, stack.y, stack.width, win.pillHeight)
                radius: win.pillRadius
            }

            // Liquid-glass light: a soft sheen across the top half, and a
            // rim that catches light at the top edge and again, fainter,
            // at the bottom.
            Rectangle {
                anchors.fill: parent
                radius: win.pillRadius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.02) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
                }
            }
            Rectangle {
                id: rimLight
                anchors.fill: parent
                radius: win.pillRadius
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.55) }
                    GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.12) }
                    GradientStop { position: 0.7; color: Qt.rgba(1, 1, 1, 0.06) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.28) }
                }
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: rimMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }
            Rectangle {
                id: rimMask
                anchors.fill: parent
                radius: win.pillRadius
                color: "transparent"
                border.width: 1.5
                border.color: "white"
                visible: false
                layer.enabled: true
            }

            // Mode: a search glyph for apps, an icon chip for files / web.
            Item {
                id: modeSlot
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: Launcher.mode === "apps" ? 24 : chip.width
                height: 32
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "search"
                    size: 24
                    color: Colors.surfaceText
                    opacity: Launcher.mode === "apps" ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }
                Rectangle {
                    id: chip
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    radius: 16
                    color: Colors.primaryContainer
                    opacity: Launcher.mode === "apps" ? 0 : 1
                    scale: Launcher.mode === "apps" ? 0.9 : 1
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: ({ web: "travel_explore", files: "folder_open", clip: "content_paste", emoji: "mood" })[Launcher.mode] ?? "search"
                        size: 18
                        color: Colors.primaryContainerText
                    }
                }
            }

            // Faint soft shadow under the typed text / placeholder (a blurred
            // copy behind it; the real text stays crisp).
            Text {
                anchors.fill: input
                anchors.topMargin: 1.5
                verticalAlignment: Text.AlignVCenter
                text: input.text !== "" ? input.text : placeholder.text
                font: input.font
                color: "black"
                opacity: 0.45
                clip: true
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.6; blurMax: 10 }
            }

            TextInput {
                id: input
                anchors.left: modeSlot.right
                anchors.leftMargin: 14
                anchors.right: hints.visible ? hints.left : parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.surfaceText
                selectionColor: Qt.alpha(Colors.primary, 0.4)
                selectedTextColor: Colors.surfaceText
                font.family: Theme.font
                font.pixelSize: 19
                clip: true
                focus: true

                onTextChanged: {
                    // A prefix typed first switches mode and turns into the chip.
                    if (Launcher.mode === "apps" && text.length > 0 && Launcher.prefixes[text[0]]) {
                        Launcher.mode = Launcher.prefixes[text[0]];
                        text = text.slice(1);
                        return;
                    }
                    Launcher.query = text;
                }

                Text {
                    id: placeholder
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: input.text === ""
                    text: Launcher.mode === "files" ? "Search files and folders"
                        : Launcher.mode === "web" ? "Search the web or type a URL"
                        : Launcher.mode === "clip" ? "Search clipboard history"
                        : Launcher.mode === "emoji" ? "Search emoji"
                        : "Search apps"
                    color: Colors.surfaceText
                    opacity: 0.92
                    font: input.font
                }

                Keys.onPressed: e => {
                    const ctrl = e.modifiers & Qt.ControlModifier;
                    if (e.key === Qt.Key_Escape) {
                        Launcher.hide();
                    } else if (e.key === Qt.Key_Backspace && text === "" && Launcher.mode !== "apps") {
                        Launcher.mode = "apps";
                    } else if (e.key === Qt.Key_Delete && Launcher.mode === "clip" && Launcher.results[list.currentIndex]?.id) {
                        Launcher.deleteClip(Launcher.results[list.currentIndex].id);
                    } else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab || (ctrl && (e.key === Qt.Key_J || e.key === Qt.Key_N))) {
                        list.move(1);
                    } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (ctrl && (e.key === Qt.Key_K || e.key === Qt.Key_P))) {
                        list.move(-1);
                    } else if (e.key === Qt.Key_PageDown) {
                        list.move(win.maxRows);
                    } else if (e.key === Qt.Key_PageUp) {
                        list.move(-win.maxRows);
                    } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                        win.activate(list.currentIndex, e.modifiers & (Qt.ShiftModifier | Qt.ControlModifier));
                    } else {
                        return;
                    }
                    e.accepted = true;
                }
            }

            // Prefix hints while the field is empty in apps mode.
            Row {
                id: hints
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                visible: opacity > 0
                opacity: Launcher.mode === "apps" && input.text === "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }

                component Hint: Rectangle {
                    property string key
                    property string label
                    height: 24
                    width: hintRow.implicitWidth + 16
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    Row {
                        id: hintRow
                        anchors.centerIn: parent
                        spacing: 5
                        Label { text: parent.parent.key; font.weight: Font.DemiBold; color: Colors.surfaceText }
                        Label { text: parent.parent.label; secondary: true }
                    }
                }
                Hint { key: "/"; label: "Files" }
                Hint { key: "?"; label: "Web" }
                Hint { key: ":"; label: "Emoji" }
            }
        }

        // ---------- results ----------
        Item {
            id: card
            y: pill.height + 10
            width: parent.width
            readonly property int rows: Math.min(win.maxRows, list.count)
            height: rows > 0 ? rows * win.rowHeight + win.cardPad * 2 : 0
            Behavior on height { NumberAnimation { id: cardAnim; duration: 220; easing.type: Easing.OutCubic } }
            clip: true
            opacity: height > 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            Glass {
                id: cardGlass
                width: parent.width
                height: parent.height
                radius: 22
            }

            ListView {
                id: list
                x: win.cardPad
                y: win.cardPad
                width: parent.width - win.cardPad * 2
                height: card.rows * win.rowHeight
                model: Launcher.results
                interactive: count > win.maxRows
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // Thin scroll indicator on the right when the list is longer
                // than the card.
                Rectangle {
                    parent: list.parent
                    visible: list.count > win.maxRows
                    x: list.x + list.width + (win.cardPad - width) / 2
                    y: list.y + list.visibleArea.yPosition * list.height
                    width: 3
                    height: Math.max(16, list.visibleArea.heightRatio * list.height)
                    radius: 1.5
                    color: Colors.surfaceText
                    opacity: 0.25
                }
                highlightMoveDuration: 0
                currentIndex: 0

                function move(d) {
                    if (count === 0) return;
                    currentIndex = Math.max(0, Math.min(count - 1, currentIndex + d));
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool current: ListView.isCurrentItem
                    // Rows are rebuilt on every keystroke (new results), so a
                    // new row shows its state straight away; only moving the
                    // selection (arrows, hover) animates.
                    property bool settled: false
                    Component.onCompleted: Qt.callLater(() => row.settled = true)
                    width: list.width
                    height: win.rowHeight

                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: Colors.secondaryContainer
                        opacity: row.current ? Theme.glassTileOpacity : rowMouse.containsMouse ? 0.25 : 0
                        Behavior on opacity { enabled: row.settled; NumberAnimation { duration: 110 } }
                    }

                    // App icon, or a Material glyph in a badge for everything else.
                    Item {
                        id: lead
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34

                        // Emoji, or a clipboard image's thumbnail.
                        Text {
                            anchors.centerIn: parent
                            visible: row.modelData.kind === "emoji"
                            text: row.modelData.emoji ?? ""
                            font.pixelSize: 26
                        }
                        Image {
                            id: thumb
                            anchors.fill: parent
                            visible: (row.modelData.image ?? "") !== "" && status === Image.Ready
                            source: row.modelData.image ? "file://" + row.modelData.image : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize: Qt.size(68, 68)
                            layer.enabled: visible
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: thumbMask }
                        }
                        Rectangle { id: thumbMask; anchors.fill: parent; radius: 8; visible: false; layer.enabled: true }
                        IconImage {
                            id: appIcon
                            anchors.fill: parent
                            visible: row.modelData.kind === "app" && status === Image.Ready
                            source: row.modelData.kind === "app" ? Quickshell.iconPath(row.modelData.icon, true) : ""
                            asynchronous: true
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            visible: !appIcon.visible && !thumb.visible && row.modelData.kind !== "emoji"
                            color: row.current ? Colors.primary : Colors.surfaceContainerHighest
                            Behavior on color { enabled: row.settled; ColorAnimation { duration: 180 } }
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: row.modelData.glyph ?? "apps"
                                size: 19
                                fill: row.current ? 1 : 0
                                color: row.current ? Colors.primaryText : Colors.surfaceText
                            }
                        }
                    }

                    Column {
                        anchors.left: lead.right
                        anchors.leftMargin: 14
                        anchors.right: keyHint.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Label {
                            width: parent.width
                            text: row.modelData.title
                            font.pixelSize: 14
                            color: row.current ? Colors.secondaryContainerText : Colors.surfaceText
                        }
                        Label {
                            width: parent.width
                            text: row.modelData.subtitle ?? ""
                            visible: text !== ""
                            secondary: true
                            elide: row.modelData.kind === "file" ? Text.ElideMiddle : Text.ElideRight
                        }
                    }

                    // What Enter does, on the selected row.
                    Label {
                        id: keyHint
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        secondary: true
                        opacity: row.current ? 1 : 0
                        text: row.modelData.kind === "file" ? "↵ Open   ⇧↵ Show in folder"
                            : row.modelData.kind === "clip" ? "↵ Paste   ⇧↵ Copy   Del Remove"
                            : row.modelData.kind === "emoji" ? "↵ Type   ⇧↵ Copy"
                            : row.modelData.kind === "app" ? "↵ Launch" : "↵"
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => win.activate(row.index, m.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))
                        onPositionChanged: list.currentIndex = row.index
                    }
                }
            }
        }
    }
}
