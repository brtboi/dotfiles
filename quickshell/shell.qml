//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
import Quickshell
import QtQuick
import "bar"
import "controlcenter"
import "launcher"
import "lock"
import "notifications"
import "overlays"
import "services"
import "settings"

ShellRoot {
    // Touch the Ui singleton so its IPC handler (qs ipc call cc ...) exists at startup.
    readonly property bool ready: Ui.ccOpen || true
    // Start the charger → power mode switching.
    readonly property bool powerAuto: PowerAuto.enabled

    WallpaperLayer {}
    Variants {
        model: Quickshell.screens
        Bar {}
    }

    ControlCenter {}
    LauncherPanel {}
    Popups {}
    MoveCursor {}
    Snipper {}
    ShortcutViewer {}
    PickerPanel {}
    ForceQuitDialog {}
    WallpaperPicker {}
    // Created on open, destroyed on close: hiding a window (visible: false)
    // hits the Qt Wayland oldestEnteredScreen crash.
    LazyLoader {
        active: Settings.open
        SettingsWindow {}
    }
    Lock {}
}
