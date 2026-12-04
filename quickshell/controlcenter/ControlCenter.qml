import Quickshell
import Quickshell.Wayland
import QtQuick
import "../components"
import "../services"

// macOS-style control center that drops down under the bar's top-right.
//
// One layer surface covering the screen *below* the bar (so the bar stays
// clickable while it's open): clicks outside the panel close it. The panel
// has a frosted Glass background (QML blur of a screen snapshot), so the
// whole reveal/retract — blur included — is a GPU animation of the panel's
// clip height; the surface itself is only resized on open and close (it
// stays mapped at 1x1 while closed so opening never waits on creation).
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
                glass.capture();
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

    // Live blur while the panel sits still (snapshot during animations).
    readonly property bool still: Ui.ccOpen && progress === 1 && !hostAnim.running
    GlassBackdrop {
        id: backdrop
        screen: win.targetScreen
        radius: 26
        active: win.still
        area: Qt.rect(panel.x, Theme.barHeight + panel.y, panel.width, panel.height)
    }
    // Swap to live once niri has had a moment to show the backdrop; swap
    // back to the snapshot immediately when anything starts moving.
    Timer { id: goLive; interval: 120; onTriggered: glass.live = win.still }
    onStillChanged: { if (still) goLive.restart(); else glass.live = false; }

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
                screen: win.targetScreen
                screenPos: Qt.point(panel.x, Theme.barHeight + panel.y)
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
                Behavior on height { NumberAnimation { id: hostAnim; duration: 260; easing.type: Easing.OutCubic } }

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
