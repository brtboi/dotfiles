import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import "../components"
import "../services"

// The force quit confirmation (Super+Q, see services/ForceQuit.qml): a small
// glass card high in the middle of the screen (launcher height) naming the app, with Cancel and a
// red Kill button. Super+Q again (or Ctrl+Q, or Kill) kills it; any other
// key, a click outside the buttons, or the 30 s countdown cancels.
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
            duration: ForceQuit.open ? 160 : 130
            easing.type: ForceQuit.open ? Easing.OutQuint : Easing.OutCubic
        }
    }

    // The open "pop": scale overshoots a little (OutBack), then settles.
    property real pop: 1
    NumberAnimation {
        id: popAnim
        target: win; property: "pop"
        from: 0.86; to: 1
        duration: 200
        easing.type: Easing.OutBack
        easing.overshoot: 2.2
    }
    Connections {
        target: ForceQuit
        function onOpenChanged() {
            if (!ForceQuit.open) return;
            keys.forceActiveFocus();
            popAnim.restart();
        }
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

    // Any click outside the buttons cancels.
    MouseArea {
        anchors.fill: parent
        enabled: ForceQuit.open
        acceptedButtons: Qt.AllButtons
        onPressed: ForceQuit.cancel()
    }

    // Open: the pop; close: shrink a bit while fading.
    readonly property real scaleNow: ForceQuit.open ? pop : 0.94 + 0.06 * progress
    readonly property bool blurOn: ForceQuit.open && progress > 0.25
    Item {
        id: cardArea
        x: card.x + card.width * (1 - win.scaleNow) / 2
        y: card.y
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
        width: 440
        height: body.implicitHeight + 48
        x: Math.round(((win.targetScreen?.width ?? 1280) - width) / 2)
        // Top edge where the launcher sits (22% down), not dead center.
        y: Math.round((win.targetScreen?.height ?? 800) * 0.22)
        opacity: Math.min(1, win.progress * 2)
        transform: Scale { origin.x: card.width / 2; origin.y: 0; xScale: win.scaleNow; yScale: win.scaleNow }

        Glass { anchors.fill: parent; radius: 26 }

        Column {
            id: body
            x: 24; y: 24
            width: card.width - 48
            spacing: 18

            Row {
                width: parent.width
                spacing: 16
                IconImage {
                    id: appIcon
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 52
                    source: win.t?.icon ?? ""
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - appIcon.width - 16
                    spacing: 3
                    Label {
                        width: parent.width
                        text: `Force quit ${win.t?.name ?? ""}?`
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }
                    Label {
                        width: parent.width
                        secondary: true
                        font.pixelSize: 14
                        text: win.t?.title ?? ""
                        visible: text !== "" && text !== win.t?.name
                    }
                }
            }

            Label {
                width: parent.width
                secondary: true
                font.pixelSize: 14
                lineHeight: 1.3
                font.features: { "tnum": 1 }
                text: {
                    const n = win.t?.windows ?? 1;
                    return `PID: ${win.t?.pid ?? "?"}\n${n} open window${n === 1 ? "" : "s"}`;
                }
            }

            // Countdown on the left, buttons on the right.
            Item {
                width: parent.width
                height: 40
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    secondary: true
                    font.pixelSize: 13
                    font.features: { "tnum": 1 }
                    text: `Cancels in ${ForceQuit.remaining} s`
                }
                Row {
                    anchors.right: parent.right
                    spacing: 10
                    DialogButton {
                        text: "Cancel"
                        onActivated: ForceQuit.cancel()
                    }
                    DialogButton {
                        text: "Kill"
                        hint: "Super + Q"
                        danger: true
                        onActivated: ForceQuit.confirm()
                    }
                }
            }
        }
    }

    component DialogButton: Rectangle {
        id: btn
        property string text
        property string hint: ""
        property bool danger: false
        signal activated()
        width: content.implicitWidth + 32
        height: 40
        radius: 20
        readonly property color fg: danger ? "white" : Colors.surfaceText
        // A real red for the destructive button (the theme's error role is a pale pink).
        color: danger ? "#d32f2f" : Qt.alpha(Colors.surfaceText, 0.08)
        Rectangle {   // state layer
            anchors.fill: parent
            radius: parent.radius
            color: btn.fg
            opacity: ma.pressed ? 0.16 : ma.containsMouse ? 0.10 : 0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 8
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.text
                color: btn.fg
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: btn.hint !== ""
                text: btn.hint
                color: Qt.alpha(btn.fg, 0.7)
                font.pixelSize: 13
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
    }
}
