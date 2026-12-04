import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts
import "../components"
import "../services"

// Control center home: connectivity (Wi-Fi, Bluetooth, Airplane) + toggles
// (Do Not Disturb, Stay Awake, KDE Connect), power mode, brightness, volume,
// now playing, and quick actions.
ColumnLayout {
    id: root

    required property var host        // ControlCenter: push(page, opener), close()
    readonly property int gap: 10

    spacing: gap

    component ConnRow: Item {
        id: cr
        property bool isDefault: false
        property bool hasMenu: true
        property string icon
        property bool on
        property string title
        property string subtitle
        signal toggle()
        signal open()
        width: parent.width
        height: 42

        CircleToggle {
            id: circle
            anchors.verticalCenter: parent.verticalCenter
            icon: cr.icon
            on: cr.on
            onActivated: cr.toggle()
        }
        Focusable {
            id: opener
            anchors.left: circle.right
            anchors.leftMargin: 4
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 40
            radius: 12
            ccDefault: cr.isDefault
            onActivated: cr.hasMenu ? cr.open() : cr.toggle()

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.right: chevron.left
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: cr.title }
                Label { width: parent.width; text: cr.subtitle; secondary: true }
            }
            MaterialIcon {
                id: chevron
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                visible: cr.hasMenu
                icon: "chevron_right"
                size: 18
                color: Colors.surfaceVariantText
            }
        }
    }

    // Compact toggle tile; the right column's three of these share the
    // connectivity tile's height. Optional chevron when it opens a submenu.
    component SquareToggle: Tile {
        id: st
        property string icon
        property bool on
        property string title
        property string subtitle
        property bool hasMenu: false
        signal toggle()
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: 42

        Focusable {
            anchors.fill: parent
            radius: parent.radius
            onActivated: st.toggle()

            Rectangle {
                id: stCircle
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: st.on ? Colors.primary : Colors.surfaceContainerHighest
                Behavior on color { ColorAnimation { duration: 180 } }
                MaterialIcon {
                    anchors.centerIn: parent
                    icon: st.icon
                    size: 17
                    fill: st.on ? 1 : 0
                    color: st.on ? Colors.primaryText : Colors.surfaceText
                }
            }
            Column {
                anchors.left: stCircle.right
                anchors.leftMargin: 8
                anchors.right: stChevron.visible ? stChevron.left : parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: st.title; font.pixelSize: Theme.fontSize - 1 }
                Label { width: parent.width; text: st.subtitle; secondary: true; visible: text !== ""; font.pixelSize: Theme.fontSize - 2 }
            }
            MaterialIcon {
                id: stChevron
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: st.hasMenu
                icon: "chevron_right"
                size: 16
                color: Colors.surfaceVariantText
            }
        }
    }

    // Tile header: title on the left, an optional clickable "value  >" on
    // the right that opens a submenu; both on one vertically-centered row.
    component TileHeader: Item {
        id: th
        property string title
        property string value
        property bool hasMenu: true
        signal open()
        height: 26

        Label {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            text: th.title
        }
        Focusable {
            visible: th.hasMenu
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            width: Math.min(valueRow.implicitWidth + 16, th.width * 0.65)
            radius: 13
            onActivated: th.open()

            Row {
                id: valueRow
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, th.width * 0.65 - 40)
                    text: th.value
                    secondary: true
                }
                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "chevron_right"
                    size: 18
                    color: Colors.surfaceVariantText
                }
            }
        }
    }

    component MediaButton: Focusable {
        property string icon
        width: 32; height: 32
        MaterialIcon { anchors.centerIn: parent; icon: parent.icon; size: 22; fill: 1 }
    }

    component ActionButton: Tile {
        id: ab
        property string icon
        property string label
        signal activated()
        Layout.fillWidth: true
        implicitHeight: 58

        Focusable {
            anchors.fill: parent
            radius: parent.radius
            onActivated: ab.activated()

            Column {
                anchors.centerIn: parent
                spacing: 3
                MaterialIcon { anchors.horizontalCenter: parent.horizontalCenter; icon: ab.icon; size: 20 }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ab.label
                    secondary: true
                    font.pixelSize: Theme.fontSize - 2
                }
            }
        }
    }

    // ---------- connectivity + toggles ----------
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap

        // Wi-Fi / Bluetooth: circle toggles on the left, rows open submenus.
        Tile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            implicitHeight: conn.implicitHeight + 16

            Column {
                id: conn
                anchors.fill: parent
                anchors.margins: 8
                spacing: 2


                ConnRow {
                    icon: Network.type === "ethernet" ? "lan" : Network.wifiEnabled ? "wifi" : "wifi_off"
                    on: Network.wifiEnabled
                    title: "Wi-Fi"
                    isDefault: true
                    subtitle: !Network.wifiEnabled ? "Off"
                            : Network.type === "wifi" ? Network.ssid
                            : Network.type === "ethernet" ? "Ethernet" : "Not connected"
                    onToggle: Network.setWifiEnabled(!Network.wifiEnabled)
                    onOpen: root.host.push("wifi")
                }

                ConnRow {
                    readonly property var adapter: Bluetooth.defaultAdapter
                    readonly property var connectedDev: Bluetooth.devices.values.find(d => d.connected)
                    visible: adapter !== null
                    icon: adapter?.enabled ? "bluetooth" : "bluetooth_disabled"
                    on: adapter?.enabled ?? false
                    title: "Bluetooth"
                    subtitle: !adapter?.enabled ? "Off" : connectedDev ? connectedDev.name : "On"
                    onToggle: if (adapter) adapter.enabled = !adapter.enabled
                    onOpen: root.host.push("bluetooth")
                }

                ConnRow {
                    hasMenu: false
                    icon: "flight"
                    on: Network.airplane
                    title: "Airplane Mode"
                    subtitle: Network.airplane ? "On" : "Off"
                    onToggle: Network.setAirplane(!Network.airplane)
                }
            }
        }

        // Compact toggles stacked on the right.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            spacing: 6


            SquareToggle {
                icon: "do_not_disturb_on"
                on: Dnd.enabled
                title: "Do Not Disturb"
                onToggle: Dnd.toggle()
            }
            SquareToggle {
                icon: "coffee"
                on: Ui.caffeine
                title: "Stay Awake"
                onToggle: Ui.caffeine = !Ui.caffeine
            }
            SquareToggle {
                readonly property var phone: KdeConnect.reachable[0] ?? null
                hasMenu: true
                icon: "smartphone"
                on: phone !== null
                title: phone ? phone.name : "KDE Connect"
                subtitle: phone ? (phone.battery >= 0 ? phone.battery + "%" + (phone.charging ? " · charging" : "") : "Connected")
                                : KdeConnect.available ? "Not reachable" : ""
                onToggle: root.host.push("kdeconnect")
            }
        }
    }

    // ---------- power mode ----------
    Tile {
        Layout.fillWidth: true
        implicitHeight: 76
        visible: PowerProfiles.profile !== undefined

        Label {
            x: 14; y: 10
            text: "Power Mode"
        }

        Row {
            id: modes
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            spacing: 6
            readonly property var options: [
                { profile: PowerProfile.PowerSaver, icon: "energy_savings_leaf", label: "Saver" },
                { profile: PowerProfile.Balanced, icon: "balance", label: "Balanced" },
                { profile: PowerProfile.Performance, icon: "bolt", label: "Performance" }
            ].filter(o => o.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)

            Repeater {
                model: modes.options

                Focusable {
                    id: seg
                    required property var modelData
                    readonly property bool active: PowerProfiles.profile === modelData.profile
                    width: (modes.width - modes.spacing * (modes.options.length - 1)) / modes.options.length
                    height: 30
                    layerColor: active ? Colors.secondaryContainerText : Colors.surfaceText
                    onActivated: PowerProfiles.profile = modelData.profile

                    Rectangle {
                        z: -1
                        anchors.fill: parent
                        radius: height / 2
                        color: seg.active ? Colors.secondaryContainer : Colors.surfaceContainerHighest
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: seg.modelData.icon
                            size: 15
                            fill: seg.active ? 1 : 0
                            color: seg.active ? Colors.secondaryContainerText : Colors.surfaceText
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.label
                            font.pixelSize: Theme.fontSize - 1
                            color: seg.active ? Colors.secondaryContainerText : Colors.surfaceText
                        }
                    }
                }
            }
        }
    }

    // ---------- display ----------
    Tile {
        Layout.fillWidth: true
        implicitHeight: 82
        visible: Brightness.available

        TileHeader {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            anchors.leftMargin: 10
            title: "Display"
            value: "Displays"
            onOpen: root.host.push("display")
        }

        Slider {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            icon: "light_mode"
            value: Brightness.value
            onIconClicked: Brightness.set(Brightness.value > 0.02 ? 0.01 : 0.5)
            onMoved: v => Brightness.set(v)
        }
    }

    // ---------- sound ----------
    Tile {
        id: sound
        Layout.fillWidth: true
        implicitHeight: 82

        readonly property PwNode sink: Pipewire.defaultAudioSink
        PwObjectTracker { objects: [sound.sink] }

        TileHeader {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            anchors.leftMargin: 10
            title: "Sound"
            value: Audio.shortName(sound.sink)
            onOpen: root.host.push("sound")
        }

        Slider {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            readonly property bool isMuted: sound.sink?.audio?.muted ?? false
            muted: isMuted
            icon: isMuted ? "volume_off" : value < 0.5 ? "volume_down" : "volume_up"
            value: Math.min(1, sound.sink?.audio?.volume ?? 0)
            onMoved: v => { if (sound.sink?.audio) { sound.sink.audio.volume = v; sound.sink.audio.muted = false; } }
            onIconClicked: if (sound.sink?.audio) sound.sink.audio.muted = !sound.sink.audio.muted
        }
    }

    // ---------- now playing ----------
    Tile {
        id: media
        Layout.fillWidth: true
        implicitHeight: 64

        readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
        visible: player !== null

        Rectangle {
            id: art
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: 10
            color: Colors.surfaceContainerHighest
            clip: true

            MaterialIcon {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                icon: "music_note"
                size: 22
                color: Colors.surfaceVariantText
            }
            Image {
                id: artImg
                anchors.fill: parent
                source: media.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 88
                sourceSize.height: 88
            }
        }

        Column {
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: controls.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            Label { width: parent.width; text: media.player?.trackTitle || media.player?.identity || "" }
            Label { width: parent.width; text: media.player?.trackArtist ?? ""; secondary: true; visible: text !== "" }
        }

        Row {
            id: controls
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0


            MediaButton {
                icon: "skip_previous"
                enabled: media.player?.canGoPrevious ?? false
                opacity: enabled ? 1 : 0.4
                onActivated: media.player.previous()
            }
            MediaButton {
                icon: media.player?.isPlaying ? "pause" : "play_arrow"
                onActivated: media.player.togglePlaying()
            }
            MediaButton {
                icon: "skip_next"
                enabled: media.player?.canGoNext ?? false
                opacity: enabled ? 1 : 0.4
                onActivated: media.player.next()
            }
        }
    }

    // ---------- quick actions ----------
    RowLayout {
        Layout.fillWidth: true
        spacing: root.gap


        ActionButton {
            icon: "lock"
            label: "Lock"
            onActivated: { root.host.close(); Quickshell.execDetached(["sh", "-c", "~/.config/niri/scripts/lock"]); }
        }
        ActionButton {
            icon: "screenshot_region"
            label: "Screenshot"
            onActivated: { root.host.close(); Quickshell.execDetached(["sh", "-c", "sleep 0.3; niri msg action screenshot"]); }
        }
        ActionButton {
            icon: "colorize"
            label: "Color"
            onActivated: { root.host.close(); Quickshell.execDetached(["sh", "-c", "sleep 0.3; ~/.config/niri/scripts/pick-color"]); }
        }
        ActionButton {
            icon: "settings"
            label: "Settings"
            onActivated: Ui.openSettings()
        }
        ActionButton {
            icon: "power_settings_new"
            label: "Power"
            onActivated: root.host.push("power")
        }
    }
}
