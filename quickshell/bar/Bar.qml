import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

PanelWindow {
    id: bar

    required property ShellScreen modelData
    screen: modelData

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    color: "transparent"
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.layer: WlrLayer.Top
    // Keyboard only while renaming a workspace inline.
    WlrLayershell.keyboardFocus: renaming ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // "Stay Awake" toggle in the control center.
    IdleInhibitor {
        window: bar
        enabled: Ui.caffeine
    }

    readonly property string screenName: bar.screen?.name ?? ""
    readonly property bool renaming: Ui.renamingOutput !== "" && Ui.renamingOutput === screenName

    // Outside clicks (see Ui.outsideClick): this screen's empty area while
    // something is open that doesn't cover it (a rename, or a panel open
    // on another screen)...
    ClickCatcher {
        screen: bar.screen
        active: Ui.renamingOutput !== ""
             || (Ui.ccOpen && Ui.ccOutput !== bar.screenName)
             || (Ui.popout !== "" && Ui.popoutOutput !== bar.screenName)
             || (Launcher.open && Launcher.output !== bar.screenName)
        onClicked: Ui.outsideClick(bar.screenName, () => false)
    }

    // ...and every press on the bar itself, seen before the pills get it
    // (then passed through, so the click still does what it normally does).
    MouseArea {
        anchors.fill: parent
        z: 1000
        acceptedButtons: Qt.AllButtons
        enabled: Ui.anythingOpen
        function hits(item, m) {
            if (!item || !item.visible || item.QsWindow.window !== bar) return false;
            const p = item.mapFromItem(this, m.x, m.y);
            return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height;
        }
        onPressed: m => {
            Ui.outsideClick(bar.screenName, what =>
                what === "rename" ? hits(workspaces.editorItem, m)
              : what === "status" ? hits(status, m)
              : hits(what, m));
            m.accepted = false;
        }
    }

    // Left: workspaces (+ active name) and system stats
    RowLayout {
        anchors { left: parent.left; leftMargin: Theme.edgeMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap

        Workspaces { id: workspaces; output: bar.screenName }
        Stats { screenName: bar.screen?.name ?? "" }
    }

    // Center: clock, with now-playing just to its right (clock stays centered)
    Clock { id: clock; anchors.centerIn: parent; screenName: bar.screen?.name ?? "" }
    // Focused app, just left of the clock (grows leftward).
    WindowTitle {
        screenName: bar.screenName
        anchors { right: clock.left; rightMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    }
    NowPlaying {
        screenName: bar.screen?.name ?? ""
        anchors { left: clock.right; leftMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    }

    // Right: mic/camera indicators, tray, notifications bell, status (+ control center toggle)
    RowLayout {
        anchors { right: parent.right; rightMargin: Theme.edgeMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap

        PrivacyIndicator { screenName: bar.screen?.name ?? "" }
        Tray { window: bar; screenName: bar.screen?.name ?? "" }
        Bell { screenName: bar.screenName }
        Status { id: status; screenName: bar.screenName }
    }
}
