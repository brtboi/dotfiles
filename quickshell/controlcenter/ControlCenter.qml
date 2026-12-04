import Quickshell
import Quickshell.Wayland
import QtQuick
import "../components"
import "../services"

// macOS-style control center that drops down under the bar's top-right.
// Two layer surfaces: an invisible fullscreen "catcher" that closes it on
// any outside click, and the panel itself, sized to its content so niri can
// blur what's behind it (layer-rule on namespace "quickshell-cc" in
// niri/config.kdl).
//
// Smoothness: resizing a layer surface costs a compositor round-trip and a
// GPU buffer reallocation, so the surface is never resized per frame. It
// stays mapped at 1x1 while closed, jumps to its final size once on open
// (and once per page change), and the animation itself is pure QML
// (opacity/translate on the GPU).
//
// Keys: arrows move focus, Enter/Space activate, Left/Right adjust sliders,
// Esc goes back from a submenu or closes.
PanelWindow {
    id: win

    readonly property var targetScreen: Quickshell.screens.find(s => s.name === Ui.ccOutput) ?? Quickshell.screens[0]
    readonly property int fullHeight: host.height + panel.pad * 2
    readonly property bool shown: Ui.ccOpen || progress > 0

    screen: targetScreen
    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 4; right: Theme.edgeMargin }
    implicitWidth: shown ? 360 : 1
    implicitHeight: shown ? Math.max(1, fullHeight) : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-cc"
    WlrLayershell.keyboardFocus: Ui.ccOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Invisible fullscreen layer below the panel: any click outside closes.
    PanelWindow {
        screen: win.targetScreen
        visible: Ui.ccOpen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-cc-catcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        MouseArea { anchors.fill: parent; onClicked: win.close() }
    }

    // 0 = closed, 1 = open; drives the drop-down animation.
    property real progress: Ui.ccOpen ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: Ui.ccOpen ? 260 : 150
            easing.type: Ui.ccOpen ? Easing.OutCubic : Easing.InQuad
        }
    }
    // Always mapped (1x1 and click-through while closed) so opening never
    // waits on surface creation.
    visible: true

    // ---- page navigation ----
    property string page: "main"
    property var openers: []           // focus to restore when going back

    function push(name) {
        openers = openers.concat([keys.Window.activeFocusItem]);
        page = name;
        Qt.callLater(() => CcNav.focusFirst(pageItem(name)));
    }
    function pop() {
        if (page === "main") { close(); return; }
        const back = openers[openers.length - 1];
        openers = openers.slice(0, -1);
        page = "main";
        Qt.callLater(() => back ? back.forceActiveFocus() : CcNav.focusFirst(pageItem("main")));
    }
    function close() { Ui.closeCc(); }
    function pageItem(name) {
        return { main: mainPage, wifi: wifiPage.item, bluetooth: btPage.item, sound: soundPage.item,
                 power: powerPage.item, kdeconnect: kdePage.item, display: displayPage.item }[name] ?? mainPage;
    }

    Connections {
        target: Ui
        function onCcOpenChanged() {
            if (Ui.ccOpen) {
                win.page = "main";
                win.openers = [];
                CcNav.keyboard = false;
                Qt.callLater(() => CcNav.focusFirst(mainPage));
                if (Ui.ccStartPage !== "main") win.push(Ui.ccStartPage);
            }
        }
        function onCcPageRequested(page) {
            if (page === "main") { win.page = "main"; win.openers = []; Qt.callLater(() => CcNav.focusFirst(mainPage)); }
            else if (page !== win.page) win.push(page);
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const dirs = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" };
            if (e.key in dirs) {
                CcNav.move(win.pageItem(win.page), dirs[e.key]);
                e.accepted = true;
            } else if (e.key === Qt.Key_Escape) {
                win.pop();
                e.accepted = true;
            } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                CcNav.keyboard = true;
            }
        }

        Rectangle {
            id: panel

            readonly property int pad: 12
            anchors.fill: parent

            // Translucent; niri blurs the windows behind it.
            radius: 26
            color: Qt.alpha(Colors.surfaceContainer, 0.72)
            border.width: 1
            border.color: Qt.alpha(Colors.outlineVariant, 0.6)
            clip: true
            visible: win.shown
            opacity: win.progress
            layer.enabled: win.progress < 1 && win.progress > 0   // fade as one texture

            // Content drops in slightly as the panel fades in.
            Item {
                anchors.fill: parent
                transform: Translate { y: -12 * (1 - win.progress) }

            Item {
                id: host
                x: panel.pad
                y: panel.pad
                width: panel.width - panel.pad * 2
                height: win.pageItem(win.page)?.implicitHeight ?? 0

                // Main sits to the left, submenus to the right; the current
                // one slides to x = 0.
                component PageSlot: Item {
                    property bool current: false
                    property int side: 1
                    width: parent.width
                    height: childrenRect.height
                    x: current ? 0 : side * 48
                    opacity: current ? 1 : 0
                    visible: current || opacity > 0
                    enabled: current
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }

                PageSlot {
                    current: win.page === "main"
                    side: -1
                    MainPage { id: mainPage; width: host.width; host: win }
                }

                component SubPage: PageSlot {
                    property alias source: loader.sourceComponent
                    property alias item: loader.item
                    Loader {
                        id: loader
                        width: parent.width
                        active: parent.current || parent.visible
                    }
                }

                SubPage {
                    id: wifiPage
                    current: win.page === "wifi"
                    source: Component { WifiPage { host: win } }
                }
                SubPage {
                    id: btPage
                    current: win.page === "bluetooth"
                    source: Component { BluetoothPage { host: win } }
                }
                SubPage {
                    id: soundPage
                    current: win.page === "sound"
                    source: Component { SoundPage { host: win } }
                }
                SubPage {
                    id: powerPage
                    current: win.page === "power"
                    source: Component { PowerPage { host: win } }
                }
                SubPage {
                    id: kdePage
                    current: win.page === "kdeconnect"
                    source: Component { KdeConnectPage { host: win } }
                }
                SubPage {
                    id: displayPage
                    current: win.page === "display"
                    source: Component { DisplayPage { host: win } }
                }
            }
            }
        }
    }
}
