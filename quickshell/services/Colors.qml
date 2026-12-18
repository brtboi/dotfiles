pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Material 3 color roles. Defaults are a dark tonal-spot scheme; if
// ~/.cache/quickshell/colors.json exists (e.g. written by matugen) its
// values override these and are reloaded live when the file changes.
// niri/scripts/theme.py writes it from the wallpaper; the wallpaper picker
// sets `preview` (same keys) while you browse, on top of both.
//
// Only the accents follow the wallpaper (`themed`: icons, the clock, the
// play button, audio bars, focused-window outline...). Backgrounds, menus,
// text and outlines always keep the defaults.
Singleton {
    id: root

    readonly property var defaults: ({
        primary: "#9ecaff",
        onPrimary: "#003258",
        primaryContainer: "#1f4a74",
        onPrimaryContainer: "#d1e4ff",
        secondary: "#bbc7db",
        secondaryContainer: "#3b4858",
        onSecondaryContainer: "#d7e3f7",
        tertiary: "#d6bee4",
        error: "#ffb4ab",
        surface: "#111418",
        surfaceContainerLow: "#191c20",
        surfaceContainer: "#1d2024",
        surfaceContainerHigh: "#272a2f",
        surfaceContainerHighest: "#32353a",
        onSurface: "#e1e2e8",
        onSurfaceVariant: "#c2c7cf",
        outline: "#8c9199",
        outlineVariant: "#42474e",
        glassTint: "#202124"
    })
    property var overrides: ({})
    property var preview: ({})

    readonly property var themed: ["primary", "onPrimary", "secondary", "tertiary"]
    function pick(name) {
        if (!themed.includes(name)) return defaults[name];
        return preview[name] ?? overrides[name] ?? defaults[name];
    }

    readonly property color primary: pick("primary")
    readonly property color primaryText: pick("onPrimary")
    readonly property color primaryContainer: pick("primaryContainer")
    readonly property color primaryContainerText: pick("onPrimaryContainer")
    readonly property color secondary: pick("secondary")
    readonly property color secondaryContainer: pick("secondaryContainer")
    readonly property color secondaryContainerText: pick("onSecondaryContainer")
    readonly property color tertiary: pick("tertiary")
    readonly property color error: pick("error")
    readonly property color surface: pick("surface")
    readonly property color surfaceContainerLow: pick("surfaceContainerLow")
    readonly property color surfaceContainer: pick("surfaceContainer")
    readonly property color surfaceContainerHigh: pick("surfaceContainerHigh")
    readonly property color surfaceContainerHighest: pick("surfaceContainerHighest")
    readonly property color surfaceText: pick("onSurface")
    readonly property color surfaceVariantText: pick("onSurfaceVariant")
    readonly property color outline: pick("outline")
    readonly property color outlineVariant: pick("outlineVariant")
    readonly property color glassTint: pick("glassTint")

    // The built-in palette, never themed: for UI that keeps its normal
    // colors whatever the wallpaper (the launcher).
    readonly property QtObject fixed: QtObject {
        readonly property color primary: root.defaults.primary
        readonly property color primaryText: root.defaults.onPrimary
        readonly property color primaryContainer: root.defaults.primaryContainer
        readonly property color primaryContainerText: root.defaults.onPrimaryContainer
        readonly property color secondary: root.defaults.secondary
        readonly property color secondaryContainer: root.defaults.secondaryContainer
        readonly property color secondaryContainerText: root.defaults.onSecondaryContainer
        readonly property color tertiary: root.defaults.tertiary
        readonly property color error: root.defaults.error
        readonly property color surface: root.defaults.surface
        readonly property color surfaceContainerLow: root.defaults.surfaceContainerLow
        readonly property color surfaceContainer: root.defaults.surfaceContainer
        readonly property color surfaceContainerHigh: root.defaults.surfaceContainerHigh
        readonly property color surfaceContainerHighest: root.defaults.surfaceContainerHighest
        readonly property color surfaceText: root.defaults.onSurface
        readonly property color surfaceVariantText: root.defaults.onSurfaceVariant
        readonly property color outline: root.defaults.outline
        readonly property color outlineVariant: root.defaults.outlineVariant
        readonly property color glassTint: root.defaults.glassTint
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell/colors.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.overrides = JSON.parse(text()); }
            catch (e) { console.warn("colors.json: " + e); }
        }
        onLoadFailed: root.overrides = ({})
    }
}
