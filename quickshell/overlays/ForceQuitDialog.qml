import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// The force quit confirmation (Super+Q, see services/ForceQuit.qml): a small
// glass card in the middle of the screen naming the app. Super+Q again (or
// Ctrl+Q) kills it; any other key or any click cancels.
//
// Same surface model as the picker: 1x1 while closed, full screen while
// open (the empty area catches the cancelling click), niri blurs the card.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === ForceQuit.output) ?? Quickshell.screens[0]
    readonly property bool shown: ForceQuit.open || progress > 0
    readonly property var t: ForceQuit.target

    screen: targetScreen
    anchors { top: true; left: true }
    implicitWidth: shown ? (targetScreen?.width ?? 1) : 1
    implicitHeight: shown ? (targetScreen?.height ?? 1) : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-quit"
    WlrLayershell.keyboardFocus: ForceQuit.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real progress: ForceQuit.open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: ForceQuit.open ? 280 : 200
            easing.type: ForceQuit.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    Connections {
        target: ForceQuit
        function onOpenChanged() { if (ForceQuit.open) keys.forceActiveFocus(); }
    }

    // Keys: Ctrl+Q confirms, lone modifiers do nothing (Super is still held
    // from the first Super+Q), everything else cancels. A second Super+Q
    // never gets here: it's niri's bind, which calls ForceQuit.ask() again.
    Item {
        id: keys
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta,
                 Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_CapsLock].includes(e.key)) return;
            if (e.key === Qt.Key_Q && (e.modifiers & Qt.ControlModifier)) ForceQuit.confirm();
            else ForceQuit.cancel();
        }
    }

    // Any click, on the card or outside it, cancels.
    MouseArea {
        anchors.fill: parent
        enabled: ForceQuit.open
        acceptedButtons: Qt.AllButtons
        onPressed: ForceQuit.cancel()
    }

    readonly property real scaleNow: 0.96 + 0.04 * progress
    readonly property bool blurOn: ForceQuit.open && progress > 0.25
    Item {
        id: cardArea
        x: card.x + card.width * (1 - win.scaleNow) / 2
        y: card.y + card.height * (1 - win.scaleNow) / 2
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
        width: 340
        height: body.implicitHeight + 36
        x: Math.round(((win.targetScreen?.width ?? 1280) - width) / 2)
        y: Math.round(((win.targetScreen?.height ?? 800) - height) / 2)
        opacity: Math.min(1, win.progress * 2)
        transform: Scale { origin.x: card.width / 2; origin.y: card.height / 2; xScale: win.scaleNow; yScale: win.scaleNow }

        Glass { anchors.fill: parent; radius: 22 }

        Column {
            id: body
            x: 18; y: 18
            width: card.width - 36
            spacing: 14

            Row {
                width: parent.width
                spacing: 12
                IconImage {
                    id: appIcon
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 40
                    source: win.t?.icon ?? ""
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - appIcon.width - 12
                    spacing: 2
                    Label {
                        width: parent.width
                        text: `Force quit ${win.t?.name ?? ""}?`
                        font.pixelSize: Theme.fontSize + 3
                        font.weight: Font.DemiBold
                    }
                    Label {
                        width: parent.width
                        secondary: true
                        text: win.t?.title ?? ""
                        visible: text !== "" && text !== win.t?.name
                    }
                }
            }

            Label {
                width: parent.width
                secondary: true
                wrapMode: Text.WordWrap
                text: {
                    const n = win.t?.windows ?? 1;
                    return `Kills the whole process (pid ${win.t?.pid ?? "?"})`
                        + (n > 1 ? `, closing all ${n} of its windows.` : ".")
                        + " Unsaved work is lost.";
                }
            }

            // The confirm hint: [Super] + [Q] again · anything else cancels.
            Row {
                spacing: 6
                Repeater {
                    model: ["Super", "Q"]
                    delegate: Row {
                        required property string modelData
                        required property int index
                        spacing: 6
                        Label {
                            visible: index > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+"
                            color: Colors.surfaceVariantText
                        }
                        Rectangle {
                            width: Math.max(26, cap.implicitWidth + 14)
                            height: 24
                            radius: 8
                            color: Qt.alpha(Colors.error, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(Colors.error, 0.5)
                            Label {
                                id: cap
                                anchors.centerIn: parent
                                text: modelData
                                color: Colors.error
                            }
                        }
                    }
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 2
                    text: "again to quit"
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    secondary: true
                    text: "· anything else cancels"
                }
            }
        }
    }
}
