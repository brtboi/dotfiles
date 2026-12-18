import Quickshell
import Quickshell.Wayland
import QtQuick
import "../components"
import "../services"

// macOS-style control center that drops down under the bar's top-right.
//
// One layer surface covering the screen *below* the bar (so the bar stays
// clickable while it's open): clicks outside the panel close it. The whole
// reveal/retract is a GPU animation of the panel's clip height; the surface
// itself is only resized on open and close (it stays mapped at 1x1 while
// closed so opening never waits on creation). The blur is niri's, live the
// whole time: BackgroundEffect asks niri to blur exactly the panel's area,
// which follows the clip as it grows and shrinks.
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
    margins { top: Theme.barHeight }
    implicitWidth: shown ? (targetScreen?.width ?? 1) : 1
    implicitHeight: shown ? (targetScreen?.height ?? 1) - Theme.barHeight : 1
    mask: shown ? null : noInput
    Region { id: noInput }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-cc"
    WlrLayershell.keyboardFocus: Ui.ccOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    visible: true

    // 0 = closed, 1 = open; drives the drop-down animation.
    property real progress: Ui.ccOpen ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: Ui.ccOpen ? 320 : 220
            easing.type: Ui.ccOpen ? Easing.OutQuint : Easing.OutCubic
        }
    }

    // ---- page navigation ----
    property string page: "main"
    onPageChanged: Ui.ccPage = page
    readonly property var pageOrder: ["main", "wifi", "bluetooth", "sound", "power", "kdeconnect", "display"]
    property var openers: []           // focus to restore when going back

    function push(name) {
        openers = openers.concat([keys.Window.aciveFocusItem]);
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

    // niri's live blur behind exactly the panel; off for the last bit of a
    // close, which is a fade.
    BackgroundEffect.blurRegion: Region {
        item: win.shown && win.progress > 0.1 ? panel : null
        radius: 26
        // Never empty: niri treats an empty blur region as the whole
        // surface and saturates the entire screen, so "off" is 1x1 px.
        width: 1; height: 1
    }

    // Click outside the panel (below the bar) → close.
    MouseArea {
        anchors.fill: parent
        enabled: Ui.ccOpen
        onClicked: win.close()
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

        // Reveal: the panel's clip grows down from the bar (and retracts
        // up on close) with the glass and content inside it.
        Item {
            id: panel

            readonly property int pad: 12
            readonly property real eased: win.progress

            x: (win.targetScreen?.width ?? 0) - width - Theme.edgeMargin
            y: 4
            width: 360
            height: win.fullHeight * eased
            visible: win.shown
            clip: true
            // The last bit of the close (and first of the open) is a fade,
            // so no empty sliver of glass lingers.
            opacity: Math.min(1, win.progress * 4)

            // Swallow clicks so they don't reach the close-on-outside area.
            MouseArea { anchors.fill: parent }

            Glass {
                id: glass
                width: parent.width
                height: parent.height
                radius: 26
                // Lighter than other glass: more of niri's blur shows, and a
                // big dark panel doesn't make the screen's adaptive backlight
                // (Dell CABC) dim and re-boost the whole picture as much.
                tintOpacity: 0.45
            }

            // Content fades in a touch behind the reveal.
            Item {
                width: parent.width
                height: win.fullHeight
                opacity: Math.min(1, win.progress * 1.4)

            Item {
                id: host
                x: panel.pad
                y: panel.pad
                width: panel.width - panel.pad * 2
                height: win.pageItem(win.page)?.implicitHeight ?? 0
                Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                // Pages have a fixed left-to-right order (main first, then the
                // submenus as their icons sit in the bar: Wi-Fi, Bluetooth,
                // Sound, ...). Pages left of the current one wait at x = -48,
                // pages right of it at +48, so switching Wi-Fi → Bluetooth
                // slides Wi-Fi out left and Bluetooth in from the right.
                component PageSlot: Item {
                    property string name
                    readonly property bool current: win.page === name
                    readonly property int side: win.pageOrder.indexOf(name) < win.pageOrder.indexOf(win.page) ? -1 : 1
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
                    name: "main"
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
                    name: "wifi"
                    source: Component { WifiPage { host: win } }
                }
                SubPage {
                    id: btPage
                    name: "bluetooth"
                    source: Component { BluetoothPage { host: win } }
                }
                SubPage {
                    id: soundPage
                    name: "sound"
                    source: Component { SoundPage { host: win } }
                }
                SubPage {
                    id: powerPage
                    name: "power"
                    source: Component { PowerPage { host: win } }
                }
                SubPage {
                    id: kdePage
                    name: "kdeconnect"
                    source: Component { KdeConnectPage { host: win } }
                }
                SubPage {
                    id: displayPage
                    name: "display"
                    source: Component { DisplayPage { host: win } }
                }
            }
            }
        }
    }
}
