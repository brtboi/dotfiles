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

    // "Stay Awake" toggle in the control center.
    IdleInhibitor {
        window: bar
        enabled: Ui.caffeine
    }

    // Left: workspaces + focused window
    RowLayout {
        anchors { left: parent.left; leftMargin: Theme.edgeMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap

        Workspaces { output: bar.screen?.name ?? "" }
        WindowTitle {}
        Stats {}
    }

    // Center: clock
    Clock { anchors.centerIn: parent }

    // Right: tray, status (+ control center toggle)
    RowLayout {
        anchors { right: parent.right; rightMargin: Theme.edgeMargin; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap

        Tray { window: bar }
        Status { screenName: bar.screen?.name ?? "" }
    }
}
