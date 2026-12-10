import Quickshell
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Io
import "../components"
import "../services"

// Material You lock screen: blurred wallpaper (or an accent-colored
// gradient), big clock, and a password pill that shows dots as you type,
// a spinner while checking, and shakes on a wrong password.
Item {
    id: root

    required property var lock
    property bool preview: false
    readonly property string wallpaper: Quickshell.env("HOME") + "/.config/niri/wallpaper.png"

    // Fade/zoom in when shown.
    property real shown: 0
    Component.onCompleted: shown = 1
    Behavior on shown { NumberAnimation { duration: 450; easing.type: Easing.OutQuint } }

    // ---------- background ----------
    Rectangle { anchors.fill: parent; color: Colors.surface }

    // Wallpaper (blurred) if ~/.config/niri/wallpaper.png exists...
    property bool hasWallpaper: false
    Process {
        running: true
        command: ["test", "-f", root.wallpaper]
        onExited: code => root.hasWallpaper = code === 0
    }

    Image {
        id: wall
        anchors.fill: parent
        visible: false
        source: root.hasWallpaper ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    MultiEffect {
        anchors.fill: parent
        visible: wall.status === Image.Ready
        source: wall
        blurEnabled: true
        blur: 1
        blurMax: 64
        scale: 1.06 - 0.04 * root.shown
        opacity: root.shown
    }

    // ...otherwise soft accent-colored glows (radial gradients fading out).
    component Glow: Shape {
        id: glow
        property color tint
        property real cx
        property real cy
        property real r
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: glow.cx; centerY: glow.cy; centerRadius: glow.r
                focalX: glow.cx; focalY: glow.cy
                GradientStop { position: 0; color: glow.tint }
                GradientStop { position: 1; color: Qt.alpha(glow.tint, 0) }
            }
            PathRectangle { x: 0; y: 0; width: glow.width; height: glow.height }
        }
    }

    Item {
        anchors.fill: parent
        visible: wall.status !== Image.Ready
        opacity: root.shown
        scale: 1.06 - 0.04 * root.shown
        Glow { tint: Colors.primaryContainer; cx: parent.width * 0.2; cy: parent.height * 0.15; r: parent.width * 0.45 }
        Glow { tint: Qt.alpha(Colors.tertiary, 0.35); cx: parent.width * 0.85; cy: parent.height * 0.75; r: parent.width * 0.4 }
        Glow { tint: Qt.alpha(Colors.secondaryContainer, 0.8); cx: parent.width * 0.35; cy: parent.height * 1.0; r: parent.width * 0.35 }
    }

    Rectangle { anchors.fill: parent; color: Qt.alpha(Colors.surface, 0.45) }

    // ---------- clock ----------
    SystemClock { id: clock; precision: SystemClock.Seconds }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.18 + 20 * (1 - root.shown)
        opacity: root.shown
        spacing: 2

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Colors.surfaceText
            font.family: Theme.font
            font.pixelSize: 128
            font.weight: Font.Light
            font.features: ({ "tnum": 1 })
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
            color: Colors.primary
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.Medium
        }
    }

    // ---------- user + password ----------
    Column {
        id: auth
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.62 + 30 * (1 - root.shown)
        opacity: root.shown
        spacing: 14

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 72; height: 72; radius: 36
            color: Colors.primaryContainer
            Text {
                anchors.centerIn: parent
                text: (root.lock.fullName || Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                color: Colors.primaryContainerText
                font.family: Theme.font
                font.pixelSize: 30
                font.weight: Font.DemiBold
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.lock.fullName || Quickshell.env("USER") || ""
            color: Colors.surfaceText
            font.family: Theme.font
            font.pixelSize: 18
            font.weight: Font.Medium
        }

        // Password pill
        Rectangle {
            id: field
            readonly property bool failed: root.lock.authState === "failed"
            readonly property bool checking: root.lock.authState === "checking"

            anchors.horizontalCenter: parent.horizontalCenter
            width: 320
            height: 52
            radius: height / 2
            color: Qt.alpha(Colors.surfaceContainerHigh, 0.92)
            border.width: 2
            border.color: failed ? Colors.error : input.activeFocus || root.preview ? Colors.primary : Colors.outlineVariant
            Behavior on border.color { ColorAnimation { duration: 180 } }

            // Shake on failure.
            property real shake: 0
            transform: Translate { x: field.shake }
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: field; property: "shake"; to: -14; duration: 50 }
                NumberAnimation { target: field; property: "shake"; to: 12; duration: 70 }
                NumberAnimation { target: field; property: "shake"; to: -8; duration: 70 }
                NumberAnimation { target: field; property: "shake"; to: 5; duration: 70 }
                NumberAnimation { target: field; property: "shake"; to: 0; duration: 60 }
            }
            Connections {
                target: root.lock
                function onAuthStateChanged() {
                    if (root.lock.authState === "failed") { shakeAnim.restart(); input.text = ""; }
                }
            }

            // Lock icon, or a fingerprint while the sensor is listening:
            // breathes while waiting, turns red on a miss.
            MaterialIcon {
                id: lockIcon
                readonly property bool fp: root.lock.fprintState !== "off"
                readonly property bool fpFailed: root.lock.fprintState === "failed"
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                icon: fp ? "fingerprint" : "lock"
                size: 20
                fill: fp ? 0 : 1
                color: field.failed || fpFailed ? Colors.error : fp ? Colors.primary : Colors.surfaceVariantText
                SequentialAnimation on opacity {
                    running: lockIcon.fp && !lockIcon.fpFailed
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { from: 1; to: 0.45; duration: 1100; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.45; to: 1; duration: 1100; easing.type: Easing.InOutSine }
                }
            }
            Connections {
                target: root.lock
                function onFprintStateChanged() { if (root.lock.fprintState === "failed") shakeAnim.restart(); }
            }

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 50
                anchors.rightMargin: 56
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                color: "transparent"           // dots are drawn below instead
                selectionColor: "transparent"
                cursorVisible: false
                cursorDelegate: Item {}
                readOnly: field.checking || root.preview
                focus: !root.preview
                font.pixelSize: 16
                onAccepted: root.lock.submit(text)
                onTextChanged: if (text !== "" && root.lock.authState === "failed") root.lock.authState = "idle"
                Keys.onEscapePressed: text = ""
            }

            // Placeholder / message
            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 50
                visible: input.text === "" && !field.checking
                text: field.failed ? root.lock.message
                    : root.lock.fprintNote !== "" ? root.lock.fprintNote
                    : root.preview ? "Password (preview)"
                    : root.lock.fprintState === "scanning" ? "Password or fingerprint"
                    : "Enter password"
                color: field.failed || (root.lock.fprintNote !== "" && root.lock.fprintNoteError) ? Colors.error : Colors.surfaceVariantText
                elide: Text.ElideRight
                width: parent.width - x - 16
                font.family: Theme.font
                font.pixelSize: 15
            }

            // One dot per character, popping in as you type.
            Row {
                x: 50
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                Repeater {
                    model: Math.min(input.text.length, 22)
                    Rectangle {
                        width: 9; height: 9; radius: 4.5
                        color: Colors.surfaceText
                        scale: 0
                        Component.onCompleted: scale = 1
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                    }
                }
            }

            // Submit button / spinner
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38; radius: 19
                color: input.text !== "" || field.checking ? Colors.primary : "transparent"
                Behavior on color { ColorAnimation { duration: 160 } }

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: field.checking ? "progress_activity" : "arrow_forward"
                    size: 20
                    color: input.text !== "" || field.checking ? Colors.primaryText : Colors.surfaceVariantText
                    RotationAnimation on rotation { running: field.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.lock.submit(input.text)
                }
            }
        }
    }

    // ---------- status, bottom right ----------
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 28
        spacing: 16
        opacity: root.shown

        Row {
            spacing: 6
            MaterialIcon { anchors.verticalCenter: parent.verticalCenter; icon: Network.icon; size: 18 }
        }
        Row {
            readonly property var dev: UPower.displayDevice
            readonly property real pct: { const p = dev?.percentage ?? 0; return p <= 1 ? p * 100 : p; }
            visible: dev?.isLaptopBattery ?? false
            spacing: 4
            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: parent.dev?.state === UPowerDeviceState.Charging ? "battery_charging_full" : "battery_full"
                fill: 1
                size: 18
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(parent.pct) + "%"
                color: Colors.surfaceText
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Medium
            }
        }
    }
}
