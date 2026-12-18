import Quickshell
import Quickshell.Services.UPower
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../components"
import "../controlcenter"
import "../services"

// The Settings app (services/Settings.qml has the data; scripts/settings.py
// reads and writes it). A normal window: sidebar on the left, the section
// on the right. Network, Bluetooth, Sound and Display reuse the control
// center's pages; everything else is built from the row types at the end
// of this file.
FloatingWindow {
    id: win

    // Lives only while open (a LazyLoader in shell.qml creates and destroys
    // it); closing it from niri (Super+W) comes back as visible = false.
    visible: true
    title: "Settings"
    // Neutral grey glass whatever the wallpaper (niri blurs behind it:
    // window rule in config.kdl); only accents (selection, switches,
    // buttons, headings) follow the theme.
    color: Qt.alpha(Colors.fixed.surface, 0.78)
    implicitWidth: 980
    implicitHeight: 700
    minimumSize: Qt.size(760, 480)
    onVisibleChanged: if (!visible) Settings.open = false

    // Stand-in for the control center, for its embedded pages.
    QtObject {
        id: pageHost
        property bool embedded: true
        function pop() {}
        function close() {}
        function push(p) { Settings.section = { wifi: "network", bluetooth: "bluetooth", sound: "sound", display: "display", power: "power" }[p] ?? Settings.section; }
    }

    // ---------- sidebar ----------
    Rectangle {
        id: sidebar
        // Collapses to an icon rail (☰ at the top; remembered in Settings).
        readonly property bool collapsed: Settings.navCollapsed
        width: collapsed ? 72 : 250
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        height: parent.height
        clip: true
        color: Qt.alpha(Colors.fixed.surfaceContainerLow, 0.55)

        Column {
            anchors.fill: parent
            anchors.margins: 12
            anchors.topMargin: 12
            spacing: 2

            Item {
                width: parent.width
                height: 48
                Rectangle {
                    id: menuBtn
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40; height: 40; radius: 20
                    color: menuMouse.containsMouse ? Qt.alpha(Colors.fixed.surfaceText, 0.08) : "transparent"
                    MaterialIcon { anchors.centerIn: parent; icon: "menu"; size: 22; color: Colors.fixed.surfaceText }
                    MouseArea {
                        id: menuMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Settings.navCollapsed = !Settings.navCollapsed
                    }
                }
                Label {
                    anchors.left: menuBtn.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Settings"
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                    opacity: sidebar.collapsed ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }
            Item { width: 1; height: 6 }

            Repeater {
                model: Settings.sections
                delegate: Rectangle {
                    id: nav
                    required property var modelData
                    readonly property bool sel: Settings.section === modelData[0]
                    width: parent.width
                    height: 40
                    radius: 20
                    color: sel ? Colors.secondaryContainer : navMouse.containsMouse ? Qt.alpha(Colors.fixed.surfaceText, 0.08) : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 16
                        spacing: 14
                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: nav.modelData[1]
                            size: 20
                            fill: nav.sel ? 1 : 0
                            color: nav.sel ? Colors.secondaryContainerText : Colors.fixed.surfaceVariantText
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: nav.modelData[2]
                            font.pixelSize: 14
                            color: nav.sel ? Colors.secondaryContainerText : Colors.fixed.surfaceText
                            opacity: sidebar.collapsed ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }
                    MouseArea {
                        id: navMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Settings.section = nav.modelData[0]
                    }
                    // Collapsed: the name on hover.
                    Rectangle {
                        parent: win.contentItem
                        visible: sidebar.collapsed && navMouse.containsMouse
                        x: sidebar.width - 4
                        y: nav.mapToItem(win.contentItem, 0, 0).y + (nav.height - height) / 2
                        z: 10
                        width: tipLabel.implicitWidth + 20
                        height: 28
                        radius: 8
                        color: Colors.fixed.surfaceContainerHighest
                        Label { id: tipLabel; anchors.centerIn: parent; text: nav.modelData[2] }
                    }
                }
            }
        }
    }

    // ---------- content ----------
    Flickable {
        id: flick
        anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        contentHeight: content.implicitHeight + 64
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Loader {
            id: content
            x: Math.max(32, (flick.width - width) / 2)
            y: 28
            width: Math.min(680, flick.width - 64)
            sourceComponent: ({
                network: networkPage, bluetooth: bluetoothPage, sound: soundPage, display: displayPage,
                wallpaper: wallpaperPage, input: inputPage, keyboard: keyboardPage, power: powerPage,
                apps: appsPage, fonts: fontsPage, about: aboutPage
            })[Settings.section] ?? aboutPage
            onSourceComponentChanged: flick.contentY = 0
        }
    }

    // ---------- sections ----------
    Component { id: networkPage; WifiPage { host: pageHost } }
    Component { id: bluetoothPage; BluetoothPage { host: pageHost } }
    Component { id: soundPage; SoundPage { host: pageHost } }

    Component {
        id: displayPage
        ColumnLayout {
            spacing: 14
            DisplayPage { Layout.fillWidth: true; host: pageHost }
            Group { title: "Brightness"; visible: Brightness.available }
            Slider {
                Layout.fillWidth: true
                visible: Brightness.available
                icon: "brightness_6"
                value: Brightness.value
                onMoved: v => Brightness.set(v)
            }
            Group { title: "Keep this layout" }
            ButtonRow {
                title: "Save display layout"
                subtitle: ({ saving: "Saving…", saved: "Saved to config.kdl: used at every login",
                             unchanged: "config.kdl already has this layout",
                             invalid: "Couldn't save (niri rejected it); nothing changed" })[Settings.displaySave]
                          ?? "Changes above apply now but are forgotten at logout; this keeps them"
                button: "Save"
                onClicked: Settings.saveDisplays()
            }
        }
    }

    Component {
        id: wallpaperPage
        ColumnLayout {
            spacing: 14
            Header { title: "Wallpaper" }
            // The current wallpaper, as it's cropped on screen.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: width * 10 / 16
                radius: 18
                color: Colors.fixed.surfaceContainerHigh
                clip: true
                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: {
                        const r = Object.values(Wallpaper.renders)[0];
                        return r?.file ? "file://" + r.file : Wallpaper.current ? "file://" + Wallpaper.current : "";
                    }
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 1200
                }
            }
            ButtonRow {
                title: "Change wallpaper"
                subtitle: "Super+B · pick, crop and set from ~/Pictures/Wallpapers"
                button: "Open picker"
                onClicked: Wallpaper.show()
            }
            SwitchRow {
                title: "Colors from wallpaper"
                subtitle: "The shell and the window border take their colors from the wallpaper"
                key: "wallpaper.colors"
            }
            ButtonRow {
                title: "Wallpaper folder"
                subtitle: "~/Pictures/Wallpapers"
                button: "Open"
                onClicked: Ui.launch(["xdg-open", Quickshell.env("HOME") + "/Pictures/Wallpapers"])
            }
        }
    }

    Component {
        id: inputPage
        ColumnLayout {
            spacing: 14
            Header { title: "Mouse & touchpad" }
            Group { title: "Touchpad" }
            SwitchRow { title: "Tap to click"; key: "touchpad.tap" }
            SwitchRow { title: "Tap and drag"; subtitle: "Double-tap and hold to drag"; key: "touchpad.drag" }
            SwitchRow { title: "Natural scrolling"; subtitle: "Content follows your fingers"; key: "touchpad.natural-scroll" }
            SwitchRow { title: "Disable while typing"; key: "touchpad.dwt" }
            SliderRow { title: "Pointer speed"; key: "touchpad.accel-speed"; from: -1; to: 1; decimals: 2 }
            SliderRow { title: "Scroll speed"; key: "touchpad.scroll-factor"; from: 0.1; to: 3; decimals: 1; suffix: "×" }
            Group { title: "Mouse" }
            SwitchRow { title: "Natural scrolling"; key: "mouse.natural-scroll" }
            SwitchRow {
                title: "Pointer acceleration"
                subtitle: "Off: the pointer moves exactly as far as the mouse"
                checked: Settings.values["mouse.accel-profile"] === "adaptive"
                onToggled: Settings.set("mouse.accel-profile", checked ? "flat" : "adaptive")
            }
            SliderRow { title: "Pointer speed"; key: "mouse.accel-speed"; from: -1; to: 1; decimals: 2 }
            SliderRow { title: "Scroll speed"; key: "mouse.scroll-factor"; from: 0.1; to: 3; decimals: 1; suffix: "×" }
        }
    }

    Component {
        id: keyboardPage
        ColumnLayout {
            spacing: 14
            Header { title: "Keyboard" }
            Group { title: "Key repeat" }
            SliderRow { title: "Delay before repeating"; key: "keyboard.repeat-delay"; from: 150; to: 1000; decimals: 0; suffix: " ms" }
            SliderRow { title: "Repeat rate"; key: "keyboard.repeat-rate"; from: 5; to: 60; decimals: 0; suffix: " /s" }
            Group { title: "Try your keys" }
            KeyTester { Layout.fillWidth: true }
            Group { title: "Shortcuts" }
            ButtonRow {
                title: "Keyboard shortcuts"
                subtitle: "Every system shortcut, with a keyboard map (Super+/)"
                button: "Show"
                onClicked: Shortcuts.show()
            }
            ButtonRow {
                title: "Change shortcuts"
                subtitle: "niri/binds.kdl; changes apply as soon as you save"
                button: "Edit"
                onClicked: Ui.launch(["code", Quickshell.env("HOME") + "/dotfiles", Quickshell.env("HOME") + "/dotfiles/niri/binds.kdl"])
            }
        }
    }

    Component {
        id: powerPage
        ColumnLayout {
            spacing: 14
            Header { title: "Power" }
            Group { title: "Power mode" }
            Row {
                spacing: 8
                Repeater {
                    model: [[PowerProfile.PowerSaver, "energy_savings_leaf", "Saver"], [PowerProfile.Balanced, "balance", "Balanced"],
                            [PowerProfile.Performance, "bolt", "Performance"]]
                        .filter(m => m[0] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
                    delegate: Chip {
                        required property var modelData
                        icon: modelData[1]
                        text: modelData[2]
                        selected: PowerProfiles.profile === modelData[0]
                        onClicked: PowerProfiles.profile = modelData[0]
                    }
                }
            }
            Label {
                secondary: true
                text: "Switches by itself when you plug in or unplug, unless you pick one here."
            }
            Group { title: "When idle" }
            ChoiceRow {
                title: "Lock the screen after"
                options: [1, 2, 5, 10, 15, 30, 60, 0].map(m => ({ id: m, name: win.minutes(m) }))
                current: Settings.values["idle.lock"] ?? 10
                onPicked: id => Settings.set("idle.lock", id)
            }
            ChoiceRow {
                title: "Turn off screens after"
                options: [1, 2, 5, 10, 15, 30, 60, 0].map(m => ({ id: m, name: win.minutes(m) }))
                current: Settings.values["idle.screen-off"] ?? 15
                onPicked: id => Settings.set("idle.screen-off", id)
            }
            Group { title: "Session" }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [["lock", "Lock", ["sh", "-c", "~/.config/niri/scripts/lock.sh"]],
                            ["bedtime", "Sleep", ["systemctl", "suspend"]],
                            ["logout", "Log out", ["niri", "msg", "action", "quit"]],
                            ["restart_alt", "Restart", ["systemctl", "reboot"]],
                            ["power_settings_new", "Shut down", ["systemctl", "poweroff"]]]
                    delegate: Chip {
                        required property var modelData
                        icon: modelData[0]
                        text: modelData[1]
                        onClicked: { Settings.hide(); Quickshell.execDetached(modelData[2]); }
                    }
                }
            }
        }
    }
    function minutes(m) { return m === 0 ? "Never" : m === 60 ? "1 hour" : m + (m === 1 ? " minute" : " minutes"); }

    Component {
        id: appsPage
        ColumnLayout {
            spacing: 14
            Header { title: "Default apps" }
            Repeater {
                model: [["browser", "Web browser"], ["files", "Folders"], ["images", "Images"], ["pdf", "PDFs"],
                        ["text", "Text files"], ["video", "Video"], ["music", "Music"], ["email", "Email"]]
                delegate: ChoiceRow {
                    required property var modelData
                    readonly property var d: Settings.defaults[modelData[0]] ?? { current: "", options: [] }
                    Layout.fillWidth: true
                    title: modelData[1]
                    options: d.options
                    current: d.current
                    emptyText: "No app installed for this"
                    onPicked: id => Settings.setDefault(modelData[0], id)
                }
            }
        }
    }

    Component {
        id: fontsPage
        ColumnLayout {
            spacing: 14
            Header { title: "Fonts" }
            Label { Layout.fillWidth: true; secondary: true; wrapMode: Text.Wrap
                    text: "For apps (GTK and KDE). Apps pick up a new font when they restart. The shell keeps its own font (Inter)." }
            Group { title: "Interface" }
            ChoiceRow {
                title: "Font"
                searchable: true
                options: (Settings.fonts.families ?? []).map(f => ({ id: f, name: f }))
                current: Settings.fonts.ui ?? ""
                onPicked: id => Settings.setFont("ui", id, Settings.fonts.uiSize ?? 10)
            }
            StepRow {
                title: "Size"
                value: Settings.fonts.uiSize ?? 10
                onChanged: v => Settings.setFont("ui", Settings.fonts.ui, v)
            }
            Group { title: "Monospace (terminals, code)" }
            ChoiceRow {
                title: "Font"
                searchable: true
                options: (Settings.fonts.monoFamilies ?? []).map(f => ({ id: f, name: f }))
                current: Settings.fonts.mono ?? ""
                onPicked: id => Settings.setFont("mono", id, Settings.fonts.monoSize ?? 10)
            }
            StepRow {
                title: "Size"
                value: Settings.fonts.monoSize ?? 10
                onChanged: v => Settings.setFont("mono", Settings.fonts.mono, v)
            }
        }
    }

    Component {
        id: aboutPage
        ColumnLayout {
            spacing: 14
            readonly property var a: Settings.about
            Header { title: "About" }
            InfoRow { title: "Device"; value: a.model ?? "" }
            InfoRow { title: "Name"; value: a.hostname ?? "" }
            InfoRow { title: "System"; value: a.os ?? "" }
            InfoRow { title: "Kernel"; value: a.kernel ?? "" }
            InfoRow { title: "Processor"; value: a.cpu ?? "" }
            InfoRow { title: "Graphics"; value: a.gpu ?? "" }
            InfoRow { title: "Memory"; value: a.memoryGb ? a.memoryGb + " GB" : "" }
            InfoRow { title: "Storage"; value: a.diskTotalGb ? `${a.diskFreeGb} GB free of ${a.diskTotalGb} GB` : "" }
            InfoRow { title: "Compositor"; value: a.niri ?? "" }
            InfoRow { title: "Shell"; value: a.quickshell ?? "" }
            InfoRow { title: "Up for"; value: a.uptimeH !== undefined ? a.uptimeH + " hours" : "" }
            Group { title: "More" }
            ButtonRow {
                title: "More settings"
                subtitle: "KDE System Settings: users, printers, date & time, everything else"
                button: "Open"
                onClicked: Ui.launch(["systemsettings"])
            }
        }
    }

    // ---------- row types ----------
    component Header: Label {
        property string title
        Layout.fillWidth: true
        Layout.bottomMargin: 4
        text: title
        font.pixelSize: 24
        font.weight: Font.DemiBold
    }

    component Group: Label {
        property string title
        Layout.fillWidth: true
        Layout.topMargin: 10
        text: title
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Colors.primary
    }

    // A card with a title (and subtitle) on the left and `control` on the right.
    component Card: Rectangle {
        id: card
        property string title
        property string subtitle: ""
        property bool clickable: false     // the whole card is a button (cardClicked)
        signal cardClicked()
        default property alias control: slot.data
        Layout.fillWidth: true
        implicitHeight: Math.max(56, texts.implicitHeight + 24)
        radius: 16
        color: cardMouse.containsMouse ? Qt.tint(Colors.fixed.surfaceContainer, Qt.alpha(Colors.fixed.surfaceText, 0.05)) : Colors.fixed.surfaceContainer
        MouseArea {
            id: cardMouse
            anchors.fill: parent
            enabled: card.clickable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.cardClicked()
        }
        Column {
            id: texts
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: slot.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label { width: parent.width; text: card.title; font.pixelSize: 14 }
            Label { width: parent.width; text: card.subtitle; secondary: true; visible: text !== ""; wrapMode: Text.Wrap; elide: Text.ElideNone }
        }
        Item {
            id: slot
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            width: childrenRect.width
            height: childrenRect.height
        }
    }

    component SwitchRow: Card {
        id: sr
        property string key: ""
        property bool checked: key ? !!Settings.values[key] : false
        signal toggled()
        onToggled: if (key) Settings.set(key, !checked)
        clickable: true
        onCardClicked: toggled()
        Switch { checked: sr.checked; onActivated: sr.toggled() }
    }

    component SliderRow: Card {
        id: sl
        property string key
        property real from: 0
        property real to: 1
        property int decimals: 1
        property string suffix: ""
        readonly property real val: Settings.values[key] ?? from
        subtitle: val.toFixed(decimals) + suffix
        Slider {
            width: 260
            icon: "tune"
            step: 0.02
            value: (sl.val - sl.from) / (sl.to - sl.from)
            onMoved: v => {
                const x = sl.from + v * (sl.to - sl.from);
                const k = Math.pow(10, sl.decimals);
                Settings.set(sl.key, sl.decimals === 0 ? Math.round(x) : Math.round(x * k) / k);
            }
        }
    }

    component ButtonRow: Card {
        id: br
        property string button
        signal clicked()
        PillButton { text: br.button; onClicked: br.clicked() }
    }

    component InfoRow: Card {
        id: ir
        property string value
        visible: value !== ""
        Label {
            width: Math.min(implicitWidth, 420)
            horizontalAlignment: Text.AlignRight
            text: ir.value
            secondary: true
            font.pixelSize: 13
        }
    }

    // A number with − and + buttons (font sizes).
    component StepRow: Card {
        id: st
        property real value
        signal changed(real v)
        Row {
            spacing: 8
            PillButton { text: "−"; onClicked: st.changed(Math.max(6, st.value - 1)) }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 36; horizontalAlignment: Text.AlignHCenter
                    text: st.value; font.pixelSize: 14; font.features: { "tnum": 1 } }
            PillButton { text: "+"; onClicked: st.changed(Math.min(32, st.value + 1)) }
        }
    }

    // Pick one of `options` ([{id, name, icon?}]): the current one on the
    // right; click to open the list under it (with a search box if
    // `searchable`).
    component ChoiceRow: ColumnLayout {
        id: cr
        property string title
        property var options: []
        property var current
        property bool searchable: false
        property string emptyText: "Nothing to choose"
        property bool expanded: false
        property string filter: ""
        signal picked(var id)
        readonly property var currentOption: options.find(o => o.id === current)
        Layout.fillWidth: true
        spacing: 4

        Card {
            title: cr.title
            clickable: cr.options.length > 0
            onCardClicked: { cr.expanded = !cr.expanded; cr.filter = ""; }
            Row {
                spacing: 8
                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!cr.currentOption?.icon
                    implicitSize: 20
                    source: cr.currentOption?.icon ? Quickshell.iconPath(cr.currentOption.icon, true) : ""
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cr.currentOption?.name ?? (cr.options.length ? (cr.current === "" ? "None" : String(cr.current)) : cr.emptyText)
                    secondary: true
                    font.pixelSize: 13
                }
                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: cr.options.length > 0
                    icon: cr.expanded ? "expand_less" : "expand_more"
                    size: 20
                    color: Colors.fixed.surfaceVariantText
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: cr.expanded
            implicitHeight: Math.min(list.contentHeight + (cr.searchable ? 52 : 8), 320)
            radius: 16
            color: Colors.fixed.surfaceContainerHigh
            clip: true

            Rectangle {
                id: search
                visible: cr.searchable
                x: 8; y: 8
                width: parent.width - 16
                height: cr.searchable ? 36 : 0
                radius: 18
                color: Colors.fixed.surfaceContainerHighest
                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: Colors.fixed.surfaceText
                    font.family: Theme.font
                    font.pixelSize: 13
                    onTextChanged: cr.filter = text
                    Label { anchors.verticalCenter: parent.verticalCenter; visible: !searchInput.text; secondary: true; text: "Search" }
                }
            }
            ListView {
                id: list
                anchors.fill: parent
                anchors.topMargin: cr.searchable ? 48 : 4
                anchors.bottomMargin: 4
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: cr.filter ? cr.options.filter(o => String(o.name).toLowerCase().includes(cr.filter.toLowerCase())) : cr.options
                delegate: Rectangle {
                    id: opt
                    required property var modelData
                    readonly property bool sel: modelData.id === cr.current
                    width: ListView.view.width - 8
                    x: 4
                    height: 40
                    radius: 12
                    color: optMouse.containsMouse ? Qt.alpha(Colors.fixed.surfaceText, 0.08) : "transparent"
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 14
                        spacing: 12
                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!opt.modelData.icon
                            implicitSize: 20
                            source: opt.modelData.icon ? Quickshell.iconPath(opt.modelData.icon, true) : ""
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: opt.modelData.name
                            font.pixelSize: 13
                            color: opt.sel ? Colors.primary : Colors.fixed.surfaceText
                        }
                    }
                    MaterialIcon {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: opt.sel
                        icon: "check"
                        size: 18
                        color: Colors.primary
                    }
                    MouseArea {
                        id: optMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { cr.picked(opt.modelData.id); cr.expanded = false; }
                    }
                }
            }
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string text
        signal clicked()
        implicitWidth: Math.max(40, pbLabel.implicitWidth + 32)
        implicitHeight: 36
        radius: 18
        color: Colors.secondaryContainer
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.secondaryContainerText
            opacity: pbMouse.pressed ? 0.16 : pbMouse.containsMouse ? 0.10 : 0
        }
        Label { id: pbLabel; anchors.centerIn: parent; text: pb.text; color: Colors.secondaryContainerText; font.pixelSize: 13 }
        MouseArea { id: pbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.clicked() }
    }

    component Chip: Rectangle {
        id: ch
        property string icon
        property string text
        property bool selected: false
        signal clicked()
        implicitWidth: chRow.implicitWidth + 32
        implicitHeight: 40
        radius: 20
        color: selected ? Colors.secondaryContainer : Colors.fixed.surfaceContainer
        Row {
            id: chRow
            anchors.centerIn: parent
            spacing: 8
            MaterialIcon { anchors.verticalCenter: parent.verticalCenter; icon: ch.icon; size: 18; fill: ch.selected ? 1 : 0
                           color: ch.selected ? Colors.secondaryContainerText : Colors.fixed.surfaceVariantText }
            Label { anchors.verticalCenter: parent.verticalCenter; text: ch.text; font.pixelSize: 13
                    color: ch.selected ? Colors.secondaryContainerText : Colors.fixed.surfaceText }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }
}
