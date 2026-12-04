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

    // Center: clock, with now-playing just to its right (clock stays centered)
    Clock { id: clock; anchors.centerIn: parent }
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
        Status { screenName: bar.screen?.name ?? "" }
    }
}
