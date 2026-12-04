//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
import Quickshell
import QtQuick
import "bar"
import "controlcenter"
import "lock"
import "services"

ShellRoot {
    // Touch the Ui singleton so its IPC handler (qs ipc call cc ...) exists at startup.
    readonly property bool ready: Ui.ccOpen || true

    Variants {
        model: Quickshell.screens
        Bar {}
    }

    ControlCenter {}
    Lock {}
}
