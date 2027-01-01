pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import qs.config
import qs.services
import qs.widgets

// System Settings: a real window with the Tahoe sidebar and working panes.
FloatingWindow {
    id: win
    title: "System Settings"
    visible: Shell.settingsOpen
    implicitWidth: 760
    implicitHeight: 640
    minimumSize: Qt.size(640, 460)
    color: "transparent"
    onVisibleChanged: if (!visible) Shell.settingsOpen = false

    property string pane: Shell.settingsPane
    property var history: []
    property var ahead: []
    function go(p) { if (p !== pane) { history = history.concat([pane]).slice(-40); ahead = []; Shell.settingsPane = p } }
    function back() { if (history.length) { ahead = ahead.concat([pane]); const h = history.slice(); Shell.settingsPane = h.pop(); history = h } }
    function forward() { if (ahead.length) { history = history.concat([pane]); const h = ahead.slice(); Shell.settingsPane = h.pop(); ahead = h } }

    // Liquid Glass refraction: the first time it is built, which takes a while
    Process {
        id: glassProc
        property bool failed: false
        onExited: code => failed = code !== 0
    }
    // Quickshell screens report logical (scaled) size; Hyprland knows the panel's real mode.
    function nativeRes(s, sep) {
        const m = Hyprland.monitorFor(s)
        return m && m.width > 0 ? m.width + sep + m.height : s.width + sep + s.height
    }
    function scaledNote(s) {
        const m = Hyprland.monitorFor(s)
        return m && m.scale && Math.abs(m.scale - 1) > 0.01 ? "  ·  looks like " + s.width + " × " + s.height + " (" + (+m.scale.toFixed(2)) + "×)" : ""
    }
    Connections { target: Shell; function onSettingsPaneChanged() { win.pane = Shell.settingsPane; flick.contentY = 0 } }

    readonly property var cur: Panes.find(pane) ?? Panes.find("appearance")
    readonly property var listed: filter ? Panes.search(filter) : Panes.all
    function step(d) {                  // ↑ ↓ in the sidebar
        const ids = listed.filter(p => p.id).map(p => p.id)
        const at = ids.indexOf(pane)
        if (ids.length) go(ids[Math.max(0, Math.min(ids.length - 1, at < 0 ? 0 : at + d))])
    }
    property string filter: ""

    Rectangle {
        id: body
        anchors.fill: parent
        radius: Theme.windowRadius
        color: Theme.windowGlass
        clip: true

        // ---- sidebar: a floating Liquid Glass pane inside the window (Tahoe) -----------------
        Rectangle {
            id: sidebar
            x: 8; y: 8
            width: 222; height: parent.height - 16
            color: Theme.sidebarGlass
            radius: Theme.windowRadius - 4
            Glass { anchors.fill: parent; radius: parent.radius; band: 10 }

            MouseArea {
                width: parent.width; height: 40
                onPressed: win.contentItem.Window.window.startSystemMove()
            }
            TrafficLights {
                x: 12; y: 12
                active: !!Hyprland.activeToplevel && Hyprland.activeToplevel.title === win.title
                canMinimize: false; canZoom: false
                onCloseClicked: Shell.settingsOpen = false
            }

            // search
            Rectangle {
                x: 12; y: 52; width: parent.width - 24; height: 28; radius: 8
                color: Theme.fillStrong
                border.width: Theme.strong ? 1 : 0; border.color: Theme.controlBorder
                FocusRing { of: find }
                Glyph { id: sg; x: 8; anchors.verticalCenter: parent.verticalCenter; name: "magnifyingglass"; size: 13; color: Theme.textSecondary }
                Glyph {
                    visible: find.text !== ""
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    name: "xmark"; size: 11; color: Theme.textSecondary
                    Accessible.role: Accessible.Button
                    Accessible.name: "Clear search"
                    MouseArea { anchors.fill: parent; anchors.margins: -7; onClicked: find.text = "" }
                }
                TextInput {
                    id: find
                    activeFocusOnTab: true
                    selectByMouse: true; selectionColor: Theme.selection; selectedTextColor: Theme.accentText
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Search settings"
                    Keys.onPressed: ev => {
                        if (ev.key === Qt.Key_Escape && text) text = ""
                        else if (ev.key === Qt.Key_Down) win.step(1)
                        else if (ev.key === Qt.Key_Up) win.step(-1)
                        else if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && win.listed.length) { if (!win.listed.some(p => p.id === win.pane)) win.go(win.listed[0].id) }
                        else return
                        ev.accepted = true
                    }
                    anchors.left: sg.right; anchors.leftMargin: 6; anchors.right: parent.right; anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.text
                    clip: true
                    onTextChanged: win.filter = text.trim().toLowerCase()
                    Text { visible: !parent.text; text: "Search"; font: parent.font; color: Theme.textTertiary }
                }
            }

            Text {
                textFormat: Text.PlainText
                visible: win.listed.length === 0
                x: 12; y: 100; width: parent.width - 24
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: "No results for “" + find.text.trim() + "”"
                font.family: Theme.font; font.pixelSize: 12; color: Theme.textSecondary
            }
            FocusRing { of: sideKeys; anchors.topMargin: 84; radius: 10; gap: -4 }
            Item {
                id: sideKeys
                activeFocusOnTab: true
                Accessible.role: Accessible.List
                Accessible.name: "Settings, " + win.cur.t
                Keys.onUpPressed: win.step(-1)
                Keys.onDownPressed: win.step(1)
            }
            Flickable {
                id: sideFlick
                x: 10; y: 90
                width: parent.width - 20; height: parent.height - 98
                contentHeight: side.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: side
                    width: parent.width
                    // user card
                    Item {
                        width: parent.width; height: 58
                        visible: !win.filter
                        Rectangle {
                            id: av
                            x: 6; anchors.verticalCenter: parent.verticalCenter
                            width: 40; height: 40; radius: 20
                            color: "#9ba0aa"
                            clip: true
                            Text { textFormat: Text.PlainText; anchors.centerIn: parent; text: Settings.fullName.charAt(0).toUpperCase(); font.family: Theme.fontRounded; font.pixelSize: 20; font.weight: Font.Bold; color: "white" }
                            Image { anchors.fill: parent; visible: status === Image.Ready; source: Settings.faceIcon; sourceSize: Qt.size(80, 80); fillMode: Image.PreserveAspectCrop }
                        }
                        Column {
                            anchors.left: av.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            Text { textFormat: Text.PlainText; text: Settings.fullName; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
                            Text { text: "Local Account"; font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary }
                        }
                    }
                    Repeater {
                        model: win.listed
                        Item {
                            id: si
                            required property var modelData
                            width: side.width
                            height: modelData.sep ? 12 : 30
                            readonly property bool picked: !modelData.sep && win.pane === modelData.id
                            onPickedChanged: if (picked) sideFlick.contentY = Math.max(0, Math.min(y, Math.max(sideFlick.contentY, y + height - sideFlick.height)))
                            Accessible.role: modelData.sep ? Accessible.Separator : Accessible.ListItem
                            Accessible.name: modelData.t || ""
                            Accessible.selected: picked
                            Accessible.onPressAction: if (!modelData.sep) win.go(modelData.id)
                            Rectangle {
                                visible: !si.modelData.sep && win.pane === si.modelData.id
                                anchors.fill: parent; radius: 7
                                color: Theme.selection
                            }
                            Rectangle {
                                anchors.fill: parent; radius: 7
                                visible: !si.modelData.sep && !si.picked && sim.containsMouse
                                color: Theme.fill
                            }
                            Rectangle {
                                id: sic
                                visible: !si.modelData.sep
                                x: 6; anchors.verticalCenter: parent.verticalCenter
                                width: 22; height: 22; radius: 6
                                color: si.modelData.c || "grey"
                                Glyph { anchors.centerIn: parent; name: si.modelData.g || ""; size: 13; color: "white" }
                            }
                            Text {
                                textFormat: Text.PlainText
                                visible: !si.modelData.sep
                                anchors.left: sic.right; anchors.leftMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                text: si.modelData.t || ""
                                font.family: Theme.font; font.pixelSize: 13
                                color: si.picked ? Theme.accentText : Theme.text
                            }
                            MouseArea { id: sim; anchors.fill: parent; hoverEnabled: true; enabled: !si.modelData.sep; onClicked: win.go(si.modelData.id) }
                        }
                    }
                }
            }
        }

        // ---- content ----------------------------------------------------------------------
        Item {
            id: content
            anchors.left: sidebar.right
            anchors.right: parent.right
            height: parent.height

            MouseArea {
                width: parent.width; height: 52
                onPressed: win.contentItem.Window.window.startSystemMove()
            }
            Row {
                x: 16; y: 14
                spacing: 12
                component Nav: Glyph {
                    id: nav
                    property string label
                    property bool can: false
                    signal clicked()
                    size: 16; color: can ? Theme.text : Theme.textDisabled
                    activeFocusOnTab: can
                    Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { nav.clicked(); ev.accepted = true } }
                    Accessible.role: Accessible.Button
                    Accessible.name: label
                    Accessible.onPressAction: if (can) clicked()
                    FocusRing { gap: 3 }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; enabled: nav.can; onClicked: nav.clicked() }
                    Tip { text: nav.can ? nav.label : "" }
                }
                Nav { name: "chevron.left"; label: "Back"; can: win.history.length > 0; onClicked: win.back() }
                Nav { name: "chevron.right"; label: "Forward"; can: win.ahead.length > 0; onClicked: win.forward() }
                Text {
                    textFormat: Text.PlainText
                    text: win.cur.t
                    font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold
                    color: Theme.text
                }
            }
            Rectangle { y: 51; width: parent.width; height: 1; color: Theme.separator; opacity: flick.contentY > 2 ? 1 : 0 }

            Flickable {
                id: flick
                y: 52
                width: parent.width; height: parent.height - 52
                contentHeight: paneLoader.height + 40
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                // what the keyboard reaches comes into view
                readonly property Item focused: Window.activeFocusItem
                onFocusedChanged: {
                    for (let p = focused; p; p = p.parent) if (p === paneLoader) {
                        const top = focused.mapToItem(contentItem, 0, 0).y
                        contentY = Math.max(0, Math.min(contentHeight - height, Math.min(top - 20, Math.max(contentY, top + focused.height + 20 - height))))
                        return
                    }
                }
                Loader {
                    id: paneLoader
                    x: 22; y: 10
                    width: flick.width - 44
                    sourceComponent: ({
                        wifi: wifiPane, bluetooth: btPane, network: networkPane, battery: batteryPane, general: generalPane,
                        appearance: appearancePane, controlcenter: ccPane, desktop: desktopPane, displays: displaysPane,
                        wallpaper: wallpaperPane, notifications: notifPane, sound: soundPane, focus: focusPane,
                        lockscreen: lockPane, keyboard: keyboardPane, trackpad: trackpadPane, update: updatePane, accessibility: accessPane
                    })[win.pane] || appearancePane
                }
            }
        }

        // the window's own glass edge (under the pop-up menus, which bring their own)
        Glass { anchors.fill: parent; radius: parent.radius }

        // in-window pop-up menus
        MouseArea {
            anchors.fill: parent
            visible: SettingsMenu.window === win.contentItem.Window.window
            onPressed: SettingsMenu.close()
        }
        MacMenu {
            id: popMenu
            readonly property bool up: SettingsMenu.window !== null && SettingsMenu.window === win.contentItem.Window.window
            property Item before: null
            visible: up
            onUpChanged: {
                if (up) { before = popMenu.Window.activeFocusItem; current = (SettingsMenu.items || []).findIndex(i => i.checked); menuKeys.forceActiveFocus() }
                else if (before) { before.forceActiveFocus(); before = null }
            }
            x: Math.max(8, Math.min(SettingsMenu.x, body.width - width - 8)); y: Math.max(8, Math.min(SettingsMenu.y, body.height - height - 8))
            availRight: body.width - 8; availBottom: body.height - 8; maxHeight: body.height - 16
            items: SettingsMenu.items
            onDone: SettingsMenu.close()
        }
        Item {
            id: menuKeys
            Keys.onPressed: ev => { if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_Tab) { SettingsMenu.close(); ev.accepted = true } else ev.accepted = popMenu.key(ev) }
        }
    }

    // ---- panes ------------------------------------------------------------------------------
    component PaneHeader: Column {
        id: ph
        property string glyph
        property color tint: Theme.blue
        property string title
        property string text
        width: parent ? parent.width : 400
        spacing: 6
        bottomPadding: 14
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 58; height: 58; radius: 14
            color: ph.tint
            Glyph { anchors.centerIn: parent; name: ph.glyph; size: 32; color: "white" }
        }
        Text { textFormat: Text.PlainText; anchors.horizontalCenter: parent.horizontalCenter; text: ph.title; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Bold; color: Theme.text }
        Text { textFormat: Text.PlainText; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: ph.text; font.family: Theme.font; font.pixelSize: 12; color: Theme.textSecondary }
    }

    Component {
        id: wifiPane
        Column {
            spacing: 18
            Component.onCompleted: Sys.scan(true)
            Component.onDestruction: Sys.scan(false)
            PaneHeader { glyph: "wifi"; title: "Wi-Fi"; text: "Set up Wi-Fi to wirelessly connect your computer to the internet. Turn on Wi-Fi, then choose a network to join." }
            SGroup {
                SRow { label: "Wi-Fi"; glyph: "wifi"; iconColor: Theme.blue; last: !Sys.activeNetwork
                    MacSwitch { checked: Sys.wifiEnabled; onToggled: v => Sys.setWifi(v) } }
                SRow { visible: !!Sys.activeNetwork; label: Sys.activeNetwork ? Sys.activeNetwork.name : ""; sub: "Connected"; last: true
                    SButton { text: "Disconnect"; onClicked: Sys.activeNetwork.disconnect() } }
            }
            SGroup {
                title: "Known Networks"
                visible: Sys.wifiEnabled && Sys.networks.some(n => n.known && !n.connected)
                Repeater {
                    model: Sys.networks.filter(n => n.known && !n.connected)
                    SRow {
                        required property var modelData
                        required property int index
                        label: modelData.name
                        last: index === Sys.networks.filter(n => n.known && !n.connected).length - 1
                        SButton { text: modelData.stateChanging ? "Connecting…" : "Connect"; enabled: !modelData.stateChanging; onClicked: modelData.connect() }
                        SButton { text: "Forget…"; onClicked: { const n = modelData; Shell.ask({ title: "Forget “" + n.name + "”?", body: "Your computer will no longer join this network on its own, and you’ll need its password to join again.", verb: "Forget", act: () => n.forget() }) } }
                    }
                }
            }
            SGroup {
                title: "Other Networks"
                visible: Sys.wifiEnabled
                SRow { visible: !Sys.networks.some(n => !n.known && n.name); label: "Looking for networks…"; last: true }
                Repeater {
                    model: Sys.networks.filter(n => !n.known && n.name).slice(0, 12)
                    SRow {
                        required property var modelData
                        required property int index
                        last: index === Math.min(12, Sys.networks.filter(n => !n.known && n.name).length) - 1
                        label: modelData.name
                        sub: modelData.stateChanging ? "Connecting…" : Sys.secured(modelData) ? "Secured" : "Open"
                        WifiGlyph { signal: parent.parent.modelData.signalStrength * 100; size: 16; color: Theme.text }
                        SButton { text: "Connect"; onClicked: { Shell.openPopup("wifi", Shell.mainScreen, 99999, 99999, modelData) } }
                    }
                }
            }
        }
    }

    Component {
        id: btPane
        Column {
            spacing: 18
            PaneHeader { glyph: "bluetooth"; title: "Bluetooth"; text: "Connect to accessories you can use for activities such as streaming music, typing and gaming." }
            SGroup {
                SRow { label: "Bluetooth"; glyph: "bluetooth"; iconColor: Theme.blue; last: true; sub: Sys.btAdapter ? "" : "No Bluetooth adapter found"
                    MacSwitch { enabled: Sys.btAdapter !== null; checked: Sys.btEnabled; onToggled: v => Sys.setBt(v) } }
            }
            SGroup {
                title: "My Devices"
                visible: Sys.btEnabled
                Repeater {
                    model: Sys.btDevices
                    SRow {
                        required property var modelData
                        required property int index
                        last: index === Sys.btDevices.length - 1
                        label: modelData.name
                        sub: modelData.connected ? ("Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")) : "Not Connected"
                        SButton { text: parent.parent.modelData.connected ? "Disconnect" : "Connect"
                            onClicked: parent.parent.modelData.connected ? parent.parent.modelData.disconnect() : parent.parent.modelData.connect() }
                    }
                }
                SRow { visible: Sys.btDevices.length === 0; label: "No paired devices"; last: true }
            }
        }
    }

    Component {
        id: networkPane
        Column {
            spacing: 18
            PaneHeader { glyph: "globe"; title: "Network"; text: "Your internet connections." }
            SGroup {
                Repeater {
                    model: Networking.devices.values
                    SRow {
                        required property var modelData
                        required property int index
                        label: modelData.type === DeviceType.Wifi ? "Wi-Fi" : "Ethernet"
                        sub: (modelData.connected ? "Connected" : "Not Connected") + " · " + modelData.name
                        last: index === Networking.devices.values.length - 1
                        glyph: modelData.type === DeviceType.Wifi ? "wifi" : "network"
                        iconColor: modelData.connected ? Theme.green : Theme.gray
                    }
                }
            }
        }
    }

    Component {
        id: batteryPane
        Column {
            spacing: 18
            PaneHeader { glyph: "bolt.fill"; tint: Theme.green; title: "Battery"; text: Math.round(Sys.batteryLevel * 100) + "% · " + (Sys.charging ? "Power Adapter" : "Battery") + (Sys.batteryTime ? " · " + Sys.batteryTime + (Sys.charging ? " until full" : " remaining") : "") }
            SGroup {
                SRow { label: "Low Power Mode"; sub: "Reduces energy use"; last: true
                    MacSwitch { checked: Sys.lowPower; onToggled: v => Sys.setLowPower(v) } }
            }
            SGroup {
                SRow { label: "Show battery percentage in menu bar"; last: true
                    MacSwitch { checked: Settings.s.batteryPercent; onToggled: v => Settings.s.batteryPercent = v } }
            }
        }
    }

    Component {
        id: generalPane
        Column {
            spacing: 18
            PaneHeader { glyph: "gearshape.fill"; tint: Theme.gray; title: "General"; text: "Manage your overall setup and preferences, such as software updates and the desktop itself." }
            SGroup {
                SRow { label: "About"; glyph: "display"; iconColor: Theme.gray; chevron: true; onClicked: Shell.openAbout("") }
                SRow { label: "Software Update"; glyph: "arrow.clockwise"; iconColor: Theme.gray; chevron: true; onClicked: win.go("update") }
                SRow { label: "Accessibility"; glyph: "person.fill"; iconColor: Theme.blue; chevron: true; last: true; onClicked: win.go("accessibility") }
            }
            SGroup {
                title: "Desktop"
                footer: "orchard runs on top of your own Hyprland setup. Switching back restores your desktop exactly as it was; your windows stay open."
                SRow { label: "Current desktop"; sub: "macOS Tahoe (orchard)"; last: Shell.otherRice === ""
                    Text { text: "Active"; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary } }
                SRow { visible: Shell.otherRice !== ""; label: "Your own desktop"; sub: Shell.otherRiceLabel; last: true
                    SButton { text: "Switch to " + Shell.otherRiceLabel + "…"; onClicked: { Shell.settingsOpen = false; Shell.confirm("switch") } } }
            }
        }
    }

    Component {
        id: updatePane
        Column {
            id: up
            spacing: 18
            property int count: -1              // -1 = still asking, -2 = no answer
            Process {
                running: true
                command: ["sh", "-c", "if command -v checkupdates >/dev/null; then checkupdates 2>/dev/null; [ $? -eq 1 ] && exit 1; exit 0; else pacman -Qu; exit 0; fi"]
                stdout: StdioCollector { id: found }
                onExited: code => up.count = code === 0 ? found.text.split("\n").filter(l => l).length : -2
            }
            PaneHeader { glyph: "arrow.clockwise"; tint: Theme.gray; title: "Software Update"
                text: up.count === -1 ? "Checking for updates…" : up.count === -2 ? "Couldn’t check for updates. Is the computer online?"
                    : up.count === 0 ? "Your computer is up to date." : up.count + (up.count === 1 ? " update is available." : " updates are available.") }
            SGroup {
                footer: "The update runs in a Terminal window, where you can read what it does and enter your password. After an update of Hyprland itself, install mac-motion again to get the window effects back."
                SRow { label: "Update the whole system"; sub: "System packages and apps"; last: true
                    SButton { text: "Update Now…"; primary: up.count > 0; onClicked: Wm.exec(Shell.bin + "orchard-term -e sh -c 'if command -v yay >/dev/null; then yay -Syu; else sudo pacman -Syu; fi; echo; read -p \"Finished. Press Enter to close.\" _'") } }
            }
        }
    }

    Component {
        id: accessPane
        Column {
            spacing: 18
            PaneHeader { glyph: "person.fill"; title: "Accessibility"; text: "Make the desktop easier to see, hear and use." }
            SGroup {
                title: "Display"
                Tog { label: "Increase contrast"; sub: "Stronger text, colours and outlines; solid panels"; key: "increaseContrast" }
                Tog { label: "Reduce transparency"; sub: "Solid menus, panels and windows"; key: "reduceTransparency"; last: true }
            }
            SGroup {
                title: "Motion"
                Tog { label: "Reduce motion"; sub: "Nothing bounces, grows or flies; the genie becomes a simple scale"; key: "reduceMotion"; last: true }
            }
            SGroup {
                title: "Pointer"
                Tog { label: "Shake the pointer to find it"; sub: "It grows while you move it quickly back and forth"; key: "shakePointer"; last: true }
            }
            SGroup {
                title: "Keyboard"
                footer: "In panels and in System Settings, Tab goes from control to control, Space presses, and the arrows change sliders and lists."
                SRow { label: "Menu bar"; Text { text: "Super+F2"; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary } }
                SRow { label: "Dock"; last: true; Text { text: "Super+F3"; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary } }
            }
        }
    }

    Component {
        id: appearancePane
        Column {
            spacing: 18
            SGroup {
                SRow {
                    label: "Appearance"
                    height: 130
                    last: false
                    RadioRow {
                        spacing: 16
                        values: ["light", "dark", "auto"]; value: Settings.s.appearance
                        onPicked: v => Settings.s.appearance = v
                        Repeater {
                            model: [{ v: "light", t: "Light" }, { v: "dark", t: "Dark" }, { v: "auto", t: "Auto" }]
                            Column {
                                id: ap
                                required property var modelData
                                spacing: 6
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: modelData.t
                                Accessible.checked: Settings.s.appearance === modelData.v
                                Accessible.onPressAction: Settings.s.appearance = modelData.v
                                Rectangle {
                                    width: 78; height: 52; radius: 8
                                    border.width: Settings.s.appearance === ap.modelData.v ? 3 : 1
                                    border.color: Settings.s.appearance === ap.modelData.v ? Theme.accent : Theme.controlBorder
                                    clip: true
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: ap.modelData.v === "dark" ? "#1c2230" : "#7fb4ff" }
                                        GradientStop { position: ap.modelData.v === "auto" ? 0.5 : 1; color: ap.modelData.v === "dark" ? "#2a3550" : "#cfe2ff" }
                                        GradientStop { position: ap.modelData.v === "auto" ? 0.51 : 1; color: ap.modelData.v === "auto" ? "#1c2230" : (ap.modelData.v === "dark" ? "#2a3550" : "#cfe2ff") }
                                    }
                                    Rectangle {
                                        x: 10; y: 10; width: 46; height: 32; radius: 4
                                        color: ap.modelData.v === "dark" ? "#2c2c2e" : "#f5f5f7"
                                        Rectangle { width: parent.width; height: 7; radius: 4; color: ap.modelData.v === "dark" ? "#3a3a3c" : "#e5e5ea" }
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: Settings.s.appearance = ap.modelData.v }
                                }
                                Text { textFormat: Text.PlainText; anchors.horizontalCenter: parent.horizontalCenter; text: ap.modelData.t; font.family: Theme.font; font.pixelSize: 11; color: Theme.text }
                            }
                        }
                    }
                }
                SRow {
                    label: "Theme colour"
                    sub: ({ multicolor: "Multicolour", blue: "Blue", purple: "Purple", pink: "Pink", red: "Red", orange: "Orange", yellow: "Yellow", green: "Green", graphite: "Graphite" })[Settings.s.accent] || "Blue"
                    RadioRow {
                        spacing: 8
                        values: ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]; value: Settings.s.accent
                        onPicked: v => Settings.s.accent = v
                        Repeater {
                            model: ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]
                            Rectangle {
                                id: acc
                                required property string modelData
                                width: 16; height: 16; radius: 8
                                color: modelData === "multicolor" ? "transparent" : (Theme.accents[modelData])
                                border.width: Settings.s.accent === modelData ? 2 : 0
                                border.color: Theme.text
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: modelData
                                Accessible.checked: Settings.s.accent === modelData
                                Accessible.onPressAction: Settings.s.accent = modelData
                                Rectangle {
                                    visible: acc.modelData === "multicolor"
                                    anchors.fill: parent; radius: 8
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: "#ff5f57" }
                                        GradientStop { position: 0.35; color: "#febc2e" }
                                        GradientStop { position: 0.65; color: "#28c840" }
                                        GradientStop { position: 1; color: "#0a84ff" }
                                    }
                                }
                                Rectangle { visible: Settings.s.accent === acc.modelData; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "white" }
                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: Settings.s.accent = acc.modelData }
                            }
                        }
                    }
                }
                SRow { label: "Contrast, motion and transparency"; sub: "In Accessibility"; chevron: true; onClicked: win.go("accessibility") }
                // hyprglass: real refraction behind the glass (a compositor plugin, built on first use)
                SRow { label: "Liquid Glass refraction"; last: true
                    sub: glassProc.running ? "Getting it ready. The first time takes a minute or two…" : glassProc.failed ? "It couldn’t be built for this version of Hyprland." : "Glass bends the light behind it, like a lens"
                    MacSwitch {
                        enabled: !glassProc.running
                        checked: Theme.glassPlugin
                        onToggled: v => { glassProc.failed = false; glassProc.command = [Shell.bin + "orchard", "glass", v ? "on" : "off"]; glassProc.running = true }
                    } }
            }
            SGroup {
                title: "Menu Bar"
                SRow { label: "Show menu bar background"; last: true
                    MacSwitch { checked: Settings.s.menuBarBackground; onToggled: v => Settings.s.menuBarBackground = v } }
            }
        }
    }

    Component {
        id: ccPane
        Column {
            spacing: 18
            component Tog: SRow {
                id: tg
                property string key
                MacSwitch { checked: Settings.s[tg.key]; onToggled: v => Settings.s[tg.key] = v }
            }
            SGroup {
                title: "Menu Bar Controls"
                footer: "Choose what shows in the menu bar. Everything is always in Control Centre."
                Tog { label: "Wi-Fi"; glyph: "wifi"; iconColor: Theme.blue; key: "showWifi" }
                Tog { label: "Bluetooth"; glyph: "bluetooth"; iconColor: Theme.blue; key: "showBluetooth" }
                Tog { label: "Sound"; glyph: "speaker.3"; iconColor: Theme.pink; key: "showSound" }
                Tog { visible: Vpn.available; label: "VPN"; glyph: "lock.fill"; iconColor: Theme.blue; key: "showVpn" }
                Tog { label: "Now Playing"; glyph: "play.fill"; iconColor: Theme.red; key: "showNowPlaying" }
                Tog { label: "Spotlight"; glyph: "magnifyingglass"; iconColor: Theme.gray; key: "showSpotlight" }
                Tog { label: "Input Sources"; glyph: "keyboard"; iconColor: Theme.gray; key: "showInput" }
                Tog { label: "Battery percentage"; glyph: "bolt.fill"; iconColor: Theme.green; key: "batteryPercent"; last: true }
            }
            SGroup {
                title: "Clock"
                Tog { label: "Show date"; key: "clockDate" }
                Tog { label: "Show the day of the week"; key: "clockWeekday" }
                Tog { label: "Use a 24-hour clock"; key: "clock24" }
                Tog { label: "Display the time with seconds"; key: "clockSeconds"; last: true }
            }
        }
    }

    Component {
        id: desktopPane
        Column {
            spacing: 18
            SGroup {
                title: "Dock"
                SRow {
                    label: "Size"
                    Text { text: "Small"; font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    MacSlider { width: 180; trackHeight: 14; value: (Settings.s.dockSize - 32) / 64; onMoved: v => Settings.s.dockSize = Math.round(32 + v * 64) }
                    Text { text: "Large"; font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                }
                SRow {
                    label: "Magnification"
                    MacSlider { visible: Settings.s.dockMagnify; width: 140; trackHeight: 14; value: (Settings.s.dockMagnifySize - 64) / 64; onMoved: v => Settings.s.dockMagnifySize = Math.round(64 + v * 64) }
                    MacSwitch { checked: Settings.s.dockMagnify; onToggled: v => Settings.s.dockMagnify = v }
                }
                SRow {
                    label: "Minimise windows using"
                    SPopup { options: [{ text: "Genie Effect", value: "genie" }, { text: "Scale Effect", value: "scale" }]; value: Settings.s.dockMinimizeEffect; onPicked: v => Settings.s.dockMinimizeEffect = v }
                }
                Tog { label: "Automatically hide and show the Dock"; key: "dockAutohide" }
                Tog { label: "Animate opening applications"; key: "dockAnimateOpen" }
                Tog { label: "Show indicators for open applications"; key: "dockIndicators"; last: true }
            }
            SGroup {
                title: "Desktop & Windows"
                Tog { label: "Show items on Desktop"; key: "desktopIcons" }
                Tog { label: "Double-click a window’s title bar to zoom"; key: "doubleClickZoom"; last: true }
            }
            SGroup {
                title: "Mission Control"
                SRow { label: "Mission Control"; sub: "Super+Tab or F3, or swipe up with three fingers"
                    SButton { text: "Open"; onClicked: { Shell.settingsOpen = false; Shell.toggleMission() } } }
                SRow { label: "Spaces"; sub: "One per screen; windows overlap. Mission Control can add more"; last: true }
            }
            SGroup {
                title: "Screenshots"
                SRow { label: "Save to"
                    SPopup { options: [{ text: "Desktop", value: "" }, { text: "Pictures", value: Settings.picturesDir + "/Screenshots" }]; value: Settings.s.screenshotDir; onPicked: v => Settings.s.screenshotDir = v } }
                Tog { label: "Show floating thumbnail"; key: "screenshotThumbnail"; last: true }
            }
        }
    }

    Component {
        id: displaysPane
        Column {
            spacing: 18
            PaneHeader { glyph: "display"; title: "Displays"; text: Quickshell.screens.map(s => s.name + " · " + win.nativeRes(s, "×")).join("   ") }
            SGroup {
                visible: Sys.hasBacklight
                SRow { label: "Brightness"; last: true
                    MacSlider { width: 240; trackHeight: 16; glyph: ""; value: Sys.brightness; onMoved: v => Sys.setBrightness(v) } }
            }
            SGroup {
                footer: "Resolution, refresh rate and arrangement come from your Hyprland monitor settings (~/.config/orchard/host.lua)."
                Repeater {
                    model: Quickshell.screens
                    SRow {
                        required property var modelData
                        label: modelData.name
                        sub: modelData.model || ""
                        Text { textFormat: Text.PlainText; text: win.nativeRes(parent.parent.modelData, " × ") + win.scaledNote(parent.parent.modelData); font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary }
                    }
                }
            }
        }
    }

    Component {
        id: wallpaperPane
        Column {
            spacing: 18
            readonly property string wpDir: Settings.dataDir + "/wallpapers"
            FolderListModel { id: wps; folder: "file://" + parent.wpDir; nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]; showDirs: false }
            FolderListModel { id: pics; folder: "file://" + Settings.picturesDir + "/Wallpapers"; nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]; showDirs: false }
            SGroup {
                SRow {
                    label: Settings.s.wallpaper ? Settings.s.wallpaper.split("/").pop() : "Tahoe"
                    sub: Settings.s.wallpaper ? "Picture" : "Dynamic · follows Light and Dark"
                    height: 96; last: true
                    Rectangle {
                        width: 120; height: 72; radius: 8; clip: true
                        Image {
                            anchors.fill: parent
                            source: Theme.wallpaperUrl
                            sourceSize: Qt.size(240, 144); fillMode: Image.PreserveAspectCrop
                        }
                    }
                }
            }
            Text { text: "Dynamic Wallpapers"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold; color: Theme.text }
            Rectangle {
                width: 132; height: 82; radius: 10; clip: true
                border.width: !Settings.s.wallpaper ? 3 : 0; border.color: Theme.accent
                activeFocusOnTab: true; FocusRing {}
                Keys.onSpacePressed: Settings.s.wallpaper = ""
                Accessible.role: Accessible.RadioButton; Accessible.name: "Tahoe, dynamic"; Accessible.checked: !Settings.s.wallpaper
                Row {
                    anchors.fill: parent; anchors.margins: parent.border.width
                    Image { width: parent.width / 2; height: parent.height; source: "file://" + Settings.dataDir + "/wallpapers/MacTahoe-day.jpeg"; sourceSize: Qt.size(160, 160); fillMode: Image.PreserveAspectCrop }
                    Image { width: parent.width / 2; height: parent.height; source: "file://" + Settings.dataDir + "/wallpapers/MacTahoe-night.jpeg"; sourceSize: Qt.size(160, 160); fillMode: Image.PreserveAspectCrop }
                }
                MouseArea { anchors.fill: parent; onClicked: Settings.s.wallpaper = "" }
            }
            Text { text: "Pictures"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold; color: Theme.text }
            Flow {
                width: parent.width
                spacing: 12
                Repeater {
                    model: [wps, pics]
                    Repeater {
                        id: src
                        required property var modelData
                        model: modelData
                        Rectangle {
                            id: wpc
                            required property string filePath
                            width: 132; height: 82; radius: 10; clip: true
                            border.width: Settings.s.wallpaper === filePath ? 3 : 0; border.color: Theme.accent
                            activeFocusOnTab: true; FocusRing {}
                            Keys.onSpacePressed: Settings.s.wallpaper = filePath
                            Accessible.role: Accessible.RadioButton; Accessible.name: filePath.split("/").pop(); Accessible.checked: Settings.s.wallpaper === filePath
                            Image { anchors.fill: parent; anchors.margins: parent.border.width; source: "file://" + wpc.filePath; sourceSize: Qt.size(264, 164); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            MouseArea { anchors.fill: parent; onClicked: Settings.s.wallpaper = wpc.filePath }
                        }
                    }
                }
            }
            Text { textFormat: Text.PlainText; width: parent.width; wrapMode: Text.Wrap; text: "Add your own pictures to " + Settings.picturesDir.replace(Settings.home, "~") + "/Wallpapers."; font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary }
        }
    }

    Component {
        id: notifPane
        Column {
            spacing: 18
            PaneHeader { glyph: "bell.fill"; tint: Theme.red; title: "Notifications"; text: "Choose how notifications appear." }
            SGroup {
                Tog { label: "Play sound for notifications"; key: "notificationSounds" }
                Tog { label: "Hide banners while the screen is shared"; sub: "They still arrive in Notification Centre"; key: "hideChatWhenSharing"; last: true }
            }
            SGroup {
                title: "Recent"
                Repeater {
                    model: Notifs.groups.slice(0, 8)
                    SRow { required property var modelData; required property int index; last: index === Math.min(8, Notifs.groups.length) - 1; label: modelData.app; sub: modelData.items.length + " notification" + (modelData.items.length > 1 ? "s" : ""); iconSource: modelData.icon || "" }
                }
                SRow { visible: Notifs.groups.length === 0; label: "No notifications"; last: true }
            }
        }
    }

    Component {
        id: soundPane
        Column {
            spacing: 18
            SGroup {
                title: "Sound Effects"
                SRow { label: "Play user interface sound effects"; last: true; MacSwitch { checked: Settings.s.uiSounds; onToggled: v => Settings.s.uiSounds = v } }
            }
            SGroup {
                title: "Output"
                SRow { label: "Output volume"
                    MacSlider { width: 220; trackHeight: 14; value: Sys.muted ? 0 : Sys.volume; onMoved: v => Sys.setVolume(v) }
                    MacSwitch { small: true; label: "Output sound"; checked: !Sys.muted; onToggled: v => Sys.toggleMute() } }
                Repeater {
                    model: Sys.sinks
                    SRow {
                        required property var modelData
                        label: modelData.description || modelData.name
                        sub: Sys.sink === modelData ? "Selected" : ""
                        SButton { visible: Sys.sink !== modelData; text: "Use"; onClicked: Sys.setSink(modelData) }
                    }
                }
            }
            SGroup {
                title: "Input"
                SRow { label: "Input volume"; sub: Sys.source ? (Sys.source.description || Sys.source.name) : "No microphone found"; last: true
                    MacSlider { enabled: Sys.source !== null; width: 220; trackHeight: 14; value: Sys.micLevel; onMoved: v => Sys.setMicLevel(v) } }
            }
        }
    }

    Component {
        id: focusPane
        Column {
            spacing: 18
            PaneHeader { glyph: "moon.fill"; tint: Theme.indigo; title: "Focus"; text: "Silence notifications while you work. Critical alerts still come through." }
            SGroup {
                SRow { label: "Do Not Disturb"; glyph: "moon.fill"; iconColor: Theme.indigo; last: true
                    MacSwitch { checked: Settings.s.doNotDisturb; onToggled: v => Settings.s.doNotDisturb = v } }
            }
            SGroup {
                footer: Notifs.screenShared ? "Your screen is being shared right now." : ""
                Tog { label: "Hide banners while the screen is shared"; glyph: "rectangle.on.rectangle"; iconColor: Theme.indigo; key: "hideChatWhenSharing"; last: true }
            }
        }
    }

    Component {
        id: lockPane
        Column {
            spacing: 18
            readonly property var waits: [1, 2, 3, 5, 10, 15, 20, 30, 60].map(m => ({ text: "For " + (m === 1 ? "1 minute" : m === 60 ? "1 hour" : m + " minutes"), value: m })).concat([{ text: "Never", value: 0 }])
            PaneHeader { glyph: "lock.fill"; tint: "#1c1c1e"; title: "Lock Screen"; text: "What happens when nobody is using the computer." }
            SGroup {
                footer: (Settings.s.lockAfterMinutes === 0 ? "Without a lock, anyone who finds the computer can use it. " : "")
                    + "The display dims half a minute before. Videos in full screen and screen recordings keep the computer awake" + (Sys.hasBattery ? "; on battery it sleeps after half an hour." : ".")
                SRow { label: "Lock the screen when inactive"
                    SPopup { options: waits; value: Settings.s.lockAfterMinutes; onPicked: v => Settings.s.lockAfterMinutes = v } }
                SRow { label: "Turn the display off when inactive"; last: true
                    SPopup { options: waits; value: Settings.s.displayOffMinutes; onPicked: v => Settings.s.displayOffMinutes = v } }
            }
            SGroup {
                SRow { label: "Lock the screen now"; sub: "Super+L"; last: true; SButton { text: "Lock"; onClicked: Shell.power("lock") } }
            }
        }
    }

    Component {
        id: keyboardPane
        Column {
            spacing: 18
            SGroup {
                title: "Text Input"
                SRow { label: "Input Sources"; sub: Sys.layouts.map(l => Sys.layoutName(l)).join(", "); last: true
                    Text { textFormat: Text.PlainText; visible: Sys.layouts.length > 1 && Sys.layoutKey !== ""; text: Sys.layoutKey + " switches"; font.family: Theme.font; font.pixelSize: 12; color: Theme.textSecondary } }
            }
            SGroup {
                title: "Keyboard Shortcuts"
                footer: "The usual Windows / Linux keys, not macOS's ⌘. Apps keep their own Ctrl and Alt shortcuts (Ctrl+C copies, Ctrl+Shift+C in terminals)."
                Repeater {
                    model: [["Spotlight", "Super+S"], ["App Switcher", "Alt+Tab"], ["Mission Control", "Super+Tab · F3"], ["Apps", "F4"], ["Finder", "Super+E"], ["System Settings", "Super+,"],
                            ["Close window", "Alt+F4"], ["Full screen", "Ctrl+Super+F"], ["Minimise / fill", "Super+↓ · Super+↑"], ["Terminal", "Ctrl+Alt+T"],
                            ["Snap left / right", "Super+← · Super+→"], ["Screenshot", "Print · Super+Print · Super+Shift+S"],
                            ["Record the screen", "Super+Shift+R"], ["Clipboard history", "Super+V"], ["Lock Screen", "Super+L"], ["Force Quit", "Ctrl+Shift+Esc"], ["Emoji & Symbols", "Super+."], ["Menu bar / Dock from the keyboard", "Super+F2 · Super+F3"], ["Back to your desktop", "Ctrl+Alt+Super+R"]]
                    SRow {
                        required property var modelData
                        required property int index
                        label: modelData[0]
                        last: modelData[0] === "Back to your desktop"
                        Text { textFormat: Text.PlainText; text: parent.parent.modelData[1]; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary }
                    }
                }
            }
        }
    }

    Component {
        id: trackpadPane
        Column {
            spacing: 18
            SGroup {
                SRow { label: "Tracking speed"
                    MacSlider { width: 200; trackHeight: 14; value: (Settings.s.pointerSpeed + 1) / 2; onMoved: v => { Settings.s.pointerSpeed = v * 2 - 1; Settings.applyInput() } } }
                SRow { label: "Tap to click"; MacSwitch { checked: Settings.s.tapToClick; onToggled: v => { Settings.s.tapToClick = v; Settings.applyInput() } } }
                SRow { label: "Natural scrolling"; sub: "Content tracks finger movement"; last: true
                    MacSwitch { checked: Settings.s.naturalScroll; onToggled: v => { Settings.s.naturalScroll = v; Settings.applyInput() } } }
            }
            SGroup {
                title: "More Gestures"
                SRow { label: "Mission Control"; sub: "Swipe up with three or four fingers; it follows your hand" }
                SRow { label: "App Exposé"; sub: "Swipe down with three or four fingers" }
                SRow { label: "Apps"; sub: "Pinch with four fingers"; last: true }
            }
        }
    }
}
