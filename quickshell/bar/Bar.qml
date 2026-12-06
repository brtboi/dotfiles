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

    // While renaming, a click anywhere else saves the name.
    ClickCatcher {
        screen: bar.screen
        active: bar.renaming
        onClicked: Ui.commitRename()
    }

    // Clicks on the bar itself, seen before the pills get them (and then
    // passed through): save a rename when the click is outside the text
    // box, and close the control center unless the click is on the status
    // pill (its icons switch the control center's page instead).
    MouseArea {
        anchors.fill: parent
        z: 1000
        acceptedButtons: Qt.AllButtons
        enabled: bar.renaming || Ui.ccOpen
        function hits(item, m) {
            if (!item || !item.visible) return false;
            const p = item.mapFromItem(this, m.x, m.y);
            return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height;
        }
        onPressed: m => {
            if (bar.renaming && !hits(workspaces.editorItem, m)) Ui.commitRename();
            if (Ui.ccOpen && !hits(status, m)) Ui.closeCc();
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
        anchors { right: clock.left; rightMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    }
    NowPlaying {
        screenName: bar.screen?.name ?? ""
        anchors { left: clock.right; leftMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    }

    // Right: mic/camera indicators, tray, status (+ control center toggle)
    RowLayout {
        anchors { right: parent.right; rightMargin: Theme.edgeMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap

        PrivacyIndicator { screenName: bar.screen?.name ?? "" }
        Tray { window: bar; screenName: bar.screen?.name ?? "" }
        Status { id: status; screenName: bar.screenName }
    }
}
