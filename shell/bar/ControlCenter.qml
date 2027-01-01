pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.config
import qs.services
import qs.widgets

// Control Center (Tahoe): glass panel of glass modules.
Item {
    id: root
    implicitWidth: 340
    implicitHeight: col.implicitHeight + 28

    readonly property int gap: 10
    readonly property int half: (width - 28 - gap) / 2

    Popover { anchors.fill: parent; radius: 26 }

    component Module: Rectangle {
        radius: Theme.moduleRadius
        color: Theme.module
        border.width: Theme.strong ? 1 : 0.5
        border.color: Theme.strong ? Theme.controlBorder : Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.9)
    }
    component Circle: Rectangle {
        id: c
        property string glyph
        property bool on: false
        property real glyphSize: 15
        property string label
        property bool toggle: true
        signal clicked()
        width: 30; height: 30; radius: 15
        activeFocusOnTab: toggle
        Keys.onPressed: ev => { if (c.toggle && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { c.clicked(); ev.accepted = true } }
        Accessible.role: Accessible.CheckBox
        Accessible.name: label
        Accessible.checked: on
        Accessible.onPressAction: clicked()
        FocusRing {}
        color: on ? Theme.selection : (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
        Glyph { anchors.centerIn: parent; name: c.glyph; size: c.glyphSize; color: c.on ? Theme.accentText : Theme.text }
        MouseArea { anchors.fill: parent; enabled: c.toggle; onClicked: c.clicked() }
    }
    // a module that is one button: a picture, its name on hover
    component Tile: Module {
        id: tl
        property string glyph
        property string label
        signal clicked()
        height: 58
        color: tlm.containsMouse || activeFocus ? Theme.moduleHover : Theme.module
        activeFocusOnTab: true
        Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { tl.clicked(); ev.accepted = true } }
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        FocusRing {}
        Glyph { anchors.centerIn: parent; name: tl.glyph; size: 20; color: Theme.text }
        MouseArea { id: tlm; anchors.fill: parent; hoverEnabled: true; onClicked: tl.clicked() }
        Tip { text: tl.label }
    }
    component Player: Glyph {
        id: pl
        property string label
        property bool can: true
        signal clicked()
        color: Theme.text
        opacity: can ? 1 : 0.35
        activeFocusOnTab: can
        Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { pl.clicked(); ev.accepted = true } }
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        FocusRing { gap: 4 }
        MouseArea { anchors.fill: parent; anchors.margins: -8; enabled: pl.can; onClicked: pl.clicked() }
    }
    component Label2: Item {
        id: l
        property string title
        property string sub
        property bool clickable: false
        signal clicked()
        implicitWidth: lc.implicitWidth; implicitHeight: lc.implicitHeight
        activeFocusOnTab: clickable
        Keys.onPressed: ev => { if (l.clickable && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { l.clicked(); ev.accepted = true } }
        Accessible.role: clickable ? Accessible.Button : Accessible.StaticText
        Accessible.name: title + (sub ? ", " + sub : "") + (clickable ? ", more" : "")
        Accessible.onPressAction: if (clickable) clicked()
        FocusRing { radius: 6; gap: 3 }
        Column {
            id: lc
            Text { textFormat: Text.PlainText; text: l.title; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
            Text { textFormat: Text.PlainText; visible: l.sub !== ""; text: l.sub; font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary; elide: Text.ElideRight; width: Math.min(110, root.half - 24 - 30 - 9) }
        }
        MouseArea { anchors.fill: parent; enabled: l.clickable; onClicked: l.clicked() }
    }

    Column {
        id: col
        x: 14; y: 14
        width: root.width - 28
        spacing: root.gap

        Row {
            spacing: root.gap
            // connectivity
            Module {
                width: root.half; height: 152
                Column {
                    anchors.fill: parent; anchors.margins: 12
                    spacing: 12
                    Row {
                        spacing: 9
                        Circle {
                            label: "Wi-Fi"
                            on: Sys.wifiEnabled
                            onClicked: Sys.setWifi(!Sys.wifiEnabled)
                            WifiGlyph { anchors.centerIn: parent; size: 15; off: false; signal: 100; color: Sys.wifiEnabled ? Theme.accentText : Theme.text }
                        }
                        Label2 {
                            anchors.verticalCenter: parent.verticalCenter
                            title: "Wi-Fi"
                            sub: !Sys.wifiEnabled ? "Off" : Sys.activeNetwork ? Sys.activeNetwork.name : (Sys.wiredDevice ? "Ethernet" : "Not Connected")
                            clickable: true; onClicked: Shell.openPopup("wifi", Shell.popupScreen, Shell.popupX, Shell.popupRight)
                        }
                    }
                    Row {
                        spacing: 9
                        Circle { label: "Bluetooth"; toggle: Sys.btAdapter !== null; glyph: "bluetooth"; on: Sys.btEnabled; onClicked: Sys.setBt(!Sys.btEnabled) }
                        Label2 {
                            anchors.verticalCenter: parent.verticalCenter
                            title: "Bluetooth"
                            sub: Sys.btAdapter ? (Sys.btEnabled ? (Sys.btDevices.filter(d => d.connected).map(d => d.name)[0] || "On") : "Off") : "Unavailable"
                            clickable: true; onClicked: Shell.openPopup("bt", Shell.popupScreen, Shell.popupX, Shell.popupRight)
                        }
                    }
                    Row {
                        spacing: 9
                        Circle {
                            label: "Low Power Mode"
                            toggle: Sys.hasBattery
                            glyph: Sys.hasBattery ? "bolt.fill" : "network"
                            on: Sys.hasBattery ? Sys.lowPower : Sys.wiredDevice !== null
                            onClicked: if (Sys.hasBattery) Sys.setLowPower(!Sys.lowPower)
                        }
                        Label2 {
                            anchors.verticalCenter: parent.verticalCenter
                            title: Sys.hasBattery ? "Low Power" : "Ethernet"
                            sub: Sys.hasBattery ? (Sys.lowPower ? "On" : "Off") : (Sys.wiredDevice ? "Connected" : "Not Connected")
                        }
                    }
                }
            }
            // Now Playing
            Module {
                width: root.half; height: 152
                Column {
                    anchors.fill: parent; anchors.margins: 12
                    spacing: 8
                    Rectangle {
                        width: 52; height: 52; radius: 10
                        color: Theme.fillStrong
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: Sys.player ? Sys.player.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(128, 128)
                        }
                        Glyph {
                            visible: !Sys.player || !Sys.player.trackArtUrl
                            anchors.centerIn: parent; name: "play.fill"; size: 20; color: Theme.textSecondary
                        }
                    }
                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: Sys.player ? (Sys.player.trackTitle || Sys.player.identity) : "Not Playing"
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text
                    }
                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        visible: !!Sys.player
                        text: Sys.player ? (Sys.player.trackArtist || "") : ""
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary
                    }
                    Row {
                        spacing: 16
                        visible: !!Sys.player
                        Player { label: "Previous"; name: "backward.fill"; size: 15; can: !!Sys.player && Sys.player.canGoPrevious; onClicked: Sys.player.previous() }
                        Player { label: Sys.player && Sys.player.isPlaying ? "Pause" : "Play"; name: Sys.player && Sys.player.isPlaying ? "pause.fill" : "play.fill"; size: 17; can: !!Sys.player && Sys.player.canTogglePlaying; onClicked: Sys.player.togglePlaying() }
                        Player { label: "Next"; name: "forward.fill"; size: 15; can: !!Sys.player && Sys.player.canGoNext; onClicked: Sys.player.next() }
                    }
                }
            }
        }

        Row {
            spacing: root.gap
            // Focus
            Module {
                width: root.half; height: 58
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12; spacing: 9
                    Circle { label: "Do Not Disturb"; glyph: "moon.fill"; on: Sys.dnd; onClicked: Sys.setDnd(!Sys.dnd)
                        color: on ? Theme.indigo : (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)) }
                    Label2 { anchors.verticalCenter: parent.verticalCenter; title: "Focus"; sub: Sys.dnd ? "Do Not Disturb" : "Off" }
                }
                MouseArea { anchors.fill: parent; z: -1; onClicked: Sys.setDnd(!Sys.dnd) }
            }
            Row {
                spacing: root.gap
                Tile { width: (root.half - root.gap) / 2; glyph: "circle.lefthalf"; label: Theme.dark ? "Turn On Light Mode" : "Turn On Dark Mode"; onClicked: Settings.s.appearance = Theme.dark ? "light" : "dark" }
                Tile { width: (root.half - root.gap) / 2; glyph: "display"; label: "Display Settings"; onClicked: { Shell.closePopup(); Shell.openSettings("displays") } }
            }
        }

        // VPN (Mullvad): circle toggles, the rest opens the server menu
        Module {
            visible: Vpn.available
            width: col.width; height: 58
            color: vpnMouse.containsMouse ? Theme.moduleHover : Theme.module
            MouseArea {
                id: vpnMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: { Vpn.refresh(); Shell.openPopup("vpn", Shell.popupScreen, Shell.popupX, Shell.popupRight) }
            }
            Circle {
                id: vpnCircle
                x: 12; anchors.verticalCenter: parent.verticalCenter
                label: "VPN"
                on: Vpn.connected
                color: Vpn.connected ? Theme.selection
                    : Vpn.busy ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                    : (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                onClicked: Vpn.toggle()
                VpnBadge { anchors.centerIn: parent; size: 11; color: Vpn.connected ? Theme.accentText : Theme.text }
            }
            Column {
                anchors.left: vpnCircle.right; anchors.leftMargin: 9
                anchors.right: vpnChevron.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                Text { text: "VPN"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
                Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    text: Vpn.summary
                    elide: Text.ElideRight
                    font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary
                }
            }
            Glyph {
                id: vpnChevron
                anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                name: "chevron.right"; size: 11; color: Theme.textSecondary
            }
        }

        Module {
            visible: Sys.hasBacklight
            width: col.width; height: 62
            Text { x: 14; y: 9; text: "Display"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
            MacSlider {
                x: 14; y: 30; width: parent.width - 28
                glyph: "sun.max"
                label: "Display brightness"
                value: Sys.brightness
                onMoved: v => Sys.setBrightness(v)
            }
        }

        Module {
            width: col.width; height: 62
            Text { x: 14; y: 9; text: "Sound"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
            MacSlider {
                x: 14; y: 30; width: parent.width - 28 - 30
                label: "Volume"
                glyph: Sys.volumeIcon
                value: Sys.muted ? 0 : Sys.volume
                onMoved: v => Sys.setVolume(v)
            }
            Player {
                anchors.right: parent.right; anchors.rightMargin: 14; y: 33
                label: "Sound Output"; name: "airplay"; size: 18
                Tip { text: parent.label }
                onClicked: { Shell.openPopup("sound", Shell.popupScreen, Shell.popupX, Shell.popupRight) }
            }
        }

        Item {
            width: col.width; height: 26
            Rectangle {
                anchors.centerIn: parent
                width: editText.implicitWidth + 24; height: 24; radius: 12
                activeFocusOnTab: true
                Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { editMouse.clicked(null); ev.accepted = true } }
                Accessible.role: Accessible.Button
                Accessible.name: "Edit Controls"
                FocusRing {}
                color: editMouse.containsMouse ? Theme.moduleHover : Theme.module
                Text { id: editText; anchors.centerIn: parent; text: "Edit Controls"; font.family: Theme.font; font.pixelSize: 12; color: Theme.text }
                MouseArea { id: editMouse; anchors.fill: parent; hoverEnabled: true; onClicked: { Shell.closePopup(); Shell.openSettings("controlcenter") } }
            }
        }
    }
}
