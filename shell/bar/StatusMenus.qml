pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.config
import qs.services
import qs.widgets

// The menus behind the menu bar extras: Wi-Fi, Battery, Bluetooth, Sound, Input Source, VPN.
Item {
    id: root
    property string kind
    implicitWidth: kind === "vpn" ? 320 : 300
    implicitHeight: col.implicitHeight + 12

    Popover {
        anchors.fill: parent
        radius: 14
        tint: Theme.menu
    }

    Column {
        id: col
        x: 6; y: 6
        width: root.width - 12

        Loader {
            width: parent.width
            sourceComponent: root.kind === "wifi" ? wifi
                : root.kind === "battery" ? battery
                : root.kind === "bt" ? bt
                : root.kind === "sound" ? sound
                : root.kind === "input" ? input
                : root.kind === "vpn" ? vpn : null
        }
    }

    // header row: bold title + optional switch
    component Header: Item {
        id: h
        property string title
        property bool hasSwitch: false
        property bool on: false
        property string trailing: ""
        signal toggled(bool v)
        width: parent ? parent.width : 280
        height: 30
        Text {
            textFormat: Text.PlainText
            x: 10; anchors.verticalCenter: parent.verticalCenter
            text: h.title
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
            color: Theme.text
        }
        Text {
            textFormat: Text.PlainText
            visible: h.trailing !== ""
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            text: h.trailing
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.textSecondary
        }
        MacSwitch {
            visible: h.hasSwitch
            label: h.title
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            checked: h.on
            onToggled: v => h.toggled(v)
        }
    }

    // network / device row with the round icon on the left
    component IconRow: Item {
        id: r
        property string glyph
        property string text
        property string sub
        property bool active: false
        property bool locked: false
        property real signal: -1
        property bool busy: false
        signal clicked()
        width: parent ? parent.width : 280
        height: sub ? 40 : 34
        activeFocusOnTab: true
        Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { r.clicked(); ev.accepted = true } }
        Accessible.role: Accessible.Button
        Accessible.name: text + (sub ? ", " + sub : "") + (locked ? ", secured" : "")
        Accessible.checked: active
        Accessible.onPressAction: clicked()
        Rectangle { anchors.fill: parent; radius: 8; color: Theme.fillStrong; visible: m.containsMouse || r.activeFocus }
        Rectangle {
            id: dot
            x: 8; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13
            color: r.active ? Theme.selection : Theme.fillStrong
            WifiGlyph {
                visible: r.signal >= 0
                anchors.centerIn: parent
                size: 15
                signal: r.signal
                color: r.active ? Theme.accentText : Theme.text
            }
            Glyph {
                visible: r.signal < 0
                anchors.centerIn: parent
                name: r.glyph; size: 14
                color: r.active ? Theme.accentText : Theme.text
            }
        }
        Column {
            anchors.left: dot.right; anchors.leftMargin: 9
            anchors.right: lock.left; anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: r.text
                elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.text
            }
            Text {
                textFormat: Text.PlainText
                visible: !!r.sub
                width: parent.width; elide: Text.ElideRight
                text: r.sub
                font.family: Theme.font; font.pixelSize: 11
                color: Theme.textSecondary
            }
        }
        Glyph {
            id: lock
            visible: r.locked
            name: "lock.fill"; size: 11
            color: Theme.textSecondary
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
        }
        MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: r.clicked() }
    }

    // ---- Wi-Fi ----------------------------------------------------------------------------
    Component {
        id: wifi
        Column {
            id: wc
            width: parent ? parent.width : 288
            property bool showOther: false
            property var pskFor: null
            property string problem: ""
            property var tried: null            // the network being joined
            function join(n, psk) {
                wc.problem = ""; wc.tried = n
                if (psk) n.connectWithPsk(psk); else n.connect()
            }
            Connections {
                target: wc.tried
                function onConnectionFailed(reason) {
                    wc.problem = Sys.wifiProblem(reason)
                    if (Sys.secured(wc.tried) && !Sys.enterprise(wc.tried)) { wc.pskFor = wc.tried; psk.forceActiveFocus(); psk.selectAll() }
                }
                function onConnectedChanged() { if (wc.tried && wc.tried.connected) { wc.pskFor = null; wc.problem = ""; psk.text = "" } }
            }
            Component.onCompleted: {
                Sys.scan(true)
                const n = Shell.popupData           // System Settings ▸ Wi-Fi ▸ Connect
                if (!n || !n.name || n.signalStrength === undefined) return
                showOther = true
                if (Sys.secured(n) && !Sys.enterprise(n)) { pskFor = n; Qt.callLater(() => psk.forceActiveFocus()) } else join(n)
            }
            Component.onDestruction: Sys.scan(false)

            Header { title: "Wi-Fi"; hasSwitch: true; on: Sys.wifiEnabled; onToggled: v => Sys.setWifi(v) }
            Sep { visible: Sys.wifiEnabled }
            SectionHeader { visible: Sys.wifiEnabled && Sys.networks.some(n => n.known); text: "Known Networks" }
            Repeater {
                model: Sys.wifiEnabled ? Sys.networks.filter(n => n.known).slice(0, 6) : []
                IconRow {
                    required property var modelData
                    text: modelData.name
                    active: modelData.connected
                    signal: modelData.signalStrength * 100
                    locked: Sys.secured(modelData)
                    sub: modelData.stateChanging ? (modelData.connected ? "Disconnecting…" : "Connecting…") : ""
                    onClicked: modelData.connected ? modelData.disconnect() : wc.join(modelData)
                }
            }
            Item {
                visible: Sys.wifiEnabled
                id: others
                width: parent.width; height: 28
                function toggle() { wc.showOther = !wc.showOther }
                activeFocusOnTab: true
                Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { toggle(); ev.accepted = true } }
                Accessible.role: Accessible.Button
                Accessible.name: "Other Networks, " + (wc.showOther ? "expanded" : "collapsed")
                Accessible.onPressAction: toggle()
                Rectangle { anchors.fill: parent; radius: 8; color: Theme.fillStrong; visible: otherM.containsMouse || others.activeFocus }
                Text {
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    text: "Other Networks"
                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                    color: Theme.textSecondary
                }
                Glyph {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    name: wc.showOther ? "chevron.down" : "chevron.right"; size: 10; color: Theme.textSecondary
                }
                MouseArea { id: otherM; anchors.fill: parent; hoverEnabled: true; onClicked: others.toggle() }
            }
            Repeater {
                model: Sys.wifiEnabled && wc.showOther ? Sys.networks.filter(n => !n.known && n.name).slice(0, 10) : []
                IconRow {
                    required property var modelData
                    text: modelData.name
                    signal: modelData.signalStrength * 100
                    locked: Sys.secured(modelData)
                    sub: modelData.stateChanging ? "Connecting…" : Sys.enterprise(modelData) ? "Needs a user name: nm-connection-editor" : ""
                    onClicked: {
                        wc.problem = ""
                        if (Sys.enterprise(modelData)) { Shell.closePopup(); Quickshell.execDetached(["nm-connection-editor"]) }
                        else if (Sys.secured(modelData)) { wc.pskFor = modelData; psk.text = ""; psk.forceActiveFocus() }
                        else wc.join(modelData)
                    }
                }
            }
            // password prompt for a new secured network
            Item {
                visible: wc.pskFor !== null
                width: parent.width; height: hint.y + hint.height + 8
                Text {
                    textFormat: Text.PlainText
                    x: 10; y: 4; width: parent.width - 20; elide: Text.ElideMiddle
                    text: wc.pskFor ? "Password for “" + wc.pskFor.name + "”" : ""
                    font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary
                }
                Rectangle {
                    x: 8; y: 24; width: parent.width - 16; height: 28; radius: 7
                    color: Theme.control; border.width: 1; border.color: Theme.accent
                    TextInput {
                        id: psk
                        property bool reveal: false
                        readonly property bool enough: text.length >= 8      // WPA takes nothing shorter
                        clip: true
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 30
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: reveal ? TextInput.Normal : TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        selectByMouse: true; selectionColor: Theme.selection; selectedTextColor: Theme.accentText
                        Accessible.role: Accessible.EditableText
                        Accessible.name: wc.pskFor ? "Password for " + wc.pskFor.name : ""
                        Accessible.passwordEdit: !reveal
                        Keys.onEscapePressed: { text = ""; wc.pskFor = null; wc.problem = "" }
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.text
                        focus: wc.pskFor !== null
                        onAccepted: if (wc.pskFor && enough) wc.join(wc.pskFor, text)
                    }
                    Glyph {
                        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                        name: psk.reveal ? "eye.slash" : "eye"; size: 15; color: Theme.textSecondary
                        Accessible.role: Accessible.Button
                        Accessible.name: psk.reveal ? "Hide password" : "Show password"
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: psk.reveal = !psk.reveal }
                        Tip { text: psk.reveal ? "Hide Password" : "Show Password" }
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    id: hint
                    x: 10; y: 57; width: parent.width - 20
                    wrapMode: Text.Wrap
                    text: wc.pskFor && wc.pskFor.stateChanging ? "Connecting…" : wc.problem ? wc.problem : psk.enough ? "Press Return to join." : "At least 8 characters."
                    font.family: Theme.font; font.pixelSize: 11
                    color: wc.problem && !(wc.pskFor && wc.pskFor.stateChanging) ? Theme.redText : Theme.textSecondary
                }
            }
            Sep {}
            MenuRow { text: "Wi-Fi Settings…"; onClicked: { Shell.closePopup(); Shell.openSettings("wifi") } }
        }
    }

    // ---- Battery --------------------------------------------------------------------------
    Component {
        id: battery
        Column {
            width: parent ? parent.width : 288
            Header { title: "Battery"; trailing: Math.round(Sys.batteryLevel * 100) + "%" }
            MenuRow {
                enabledRow: false
                text: Sys.charging ? (Sys.batteryLevel >= 0.995 ? "Battery Is Fully Charged" : "Power Source: Power Adapter") : "Power Source: Battery"
            }
            MenuRow {
                visible: Sys.batteryTime !== ""
                enabledRow: false
                text: (Sys.charging ? "Time until full: " : "Time remaining: ") + Sys.batteryTime
            }
            Sep {}
            Item {
                width: parent.width; height: 30
                Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "Low Power Mode"; font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                MacSwitch {
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    label: "Low Power Mode"
                    checked: Sys.lowPower
                    onToggled: v => Sys.setLowPower(v)
                }
            }
            Sep {}
            MenuRow { text: "Battery Settings…"; onClicked: { Shell.closePopup(); Shell.openSettings("battery") } }
        }
    }

    // ---- Bluetooth ------------------------------------------------------------------------
    Component {
        id: bt
        Column {
            width: parent ? parent.width : 288
            Header { title: "Bluetooth"; hasSwitch: Sys.btAdapter !== null; on: Sys.btEnabled; onToggled: v => Sys.setBt(v) }
            Sep { visible: Sys.btEnabled }
            SectionHeader { visible: Sys.btEnabled && Sys.btDevices.length > 0; text: "Devices" }
            MenuRow { visible: Sys.btEnabled && Sys.btDevices.length === 0; enabledRow: false; text: "No paired devices" }
            MenuRow { visible: !Sys.btAdapter; enabledRow: false; text: "No Bluetooth adapter found" }
            Repeater {
                model: Sys.btEnabled ? Sys.btDevices : []
                IconRow {
                    required property var modelData
                    glyph: "bluetooth"
                    text: modelData.name
                    sub: modelData.state === BluetoothDeviceState.Connecting ? "Connecting…" : modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                        : modelData.connected && modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%" : ""
                    active: modelData.connected
                    onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                }
            }
            Sep {}
            MenuRow { text: "Bluetooth Settings…"; onClicked: { Shell.closePopup(); Shell.openSettings("bluetooth") } }
        }
    }

    // ---- Sound ----------------------------------------------------------------------------
    Component {
        id: sound
        Column {
            width: parent ? parent.width : 288
            spacing: 2
            Header { title: "Sound" }
            MacSlider {
                x: 10; width: parent.width - 20
                label: "Volume"; glyph: Sys.volumeIcon
                value: Sys.muted ? 0 : Sys.volume
                onMoved: v => Sys.setVolume(v)
            }
            Item { width: 1; height: 6 }
            Sep {}
            SectionHeader { text: "Output" }
            MenuRow { visible: Sys.sinks.length === 0; enabledRow: false; text: "No output devices" }
            Repeater {
                model: Sys.sinks
                IconRow {
                    required property var modelData
                    glyph: "speaker.2"
                    text: modelData.description || modelData.nickname || modelData.name
                    active: Sys.sink === modelData
                    onClicked: Sys.setSink(modelData)
                }
            }
            Sep {}
            MenuRow { text: "Sound Settings…"; onClicked: { Shell.closePopup(); Shell.openSettings("sound") } }
        }
    }

    // ---- Input source ---------------------------------------------------------------------
    Component {
        id: input
        Column {
            width: parent ? parent.width : 288
            Repeater {
                model: Sys.layouts
                MenuRow {
                    required property string modelData
                    required property int index
                    accentHover: true
                    checkColumn: true
                    checked: Sys.layoutIndex === index
                    text: Sys.layoutName(modelData)
                    onClicked: { Sys.setLayout(index); Shell.closePopup() }
                }
            }
            Sep {}
            MenuRow { accentHover: true; checkColumn: true; text: "Show Emoji & Symbols"; onClicked: { Shell.closePopup(); Shell.openSpotlight("emoji") } }
            MenuRow { accentHover: true; checkColumn: true; text: "Open Keyboard Settings…"; onClicked: { Shell.closePopup(); Shell.openSettings("keyboard") } }
        }
    }

    // ---- VPN (Mullvad) ----------------------------------------------------------------------
    // label on the left, value on the right (read-only facts)
    component KV: Item {
        id: kv
        property string label
        property string value
        width: parent ? parent.width : 300
        height: 24
        Text {
            textFormat: Text.PlainText
            id: kvl
            x: 10; anchors.verticalCenter: parent.verticalCenter
            text: kv.label
            font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary
        }
        Text {
            textFormat: Text.PlainText
            anchors.left: kvl.right; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: kv.value
            elide: Text.ElideMiddle
            font.family: Theme.font; font.pixelSize: 13; color: Theme.text
        }
    }
    // server picker row: checkmark column, name, note, optional disclosure chevron
    component PickRow: Item {
        id: pr
        property string text
        property string sub
        property bool checked: false
        property int indent: 0
        property int expander: -1        // -1 none, 0 collapsed, 1 expanded
        property bool dim: false
        readonly property bool hot: (pm.containsMouse || activeFocus) && !pr.dim
        activeFocusOnTab: !dim
        Keys.onPressed: ev => {
            if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { pr.clicked(); ev.accepted = true }
            else if (pr.expander >= 0 && ev.key === (pr.expander ? Qt.Key_Left : Qt.Key_Right)) { pr.expand(); ev.accepted = true }
        }
        Accessible.role: Accessible.RadioButton
        Accessible.name: text + (sub ? ", " + sub : "")
        Accessible.checked: checked
        Accessible.onPressAction: clicked()
        signal clicked()
        signal expand()
        width: parent ? parent.width : 300
        height: 26
        Rectangle { anchors.fill: parent; radius: 7; color: Theme.selection; visible: pr.hot }
        Glyph {
            x: 9 + pr.indent; anchors.verticalCenter: parent.verticalCenter
            visible: pr.checked
            name: "checkmark"; size: 11
            color: pr.hot ? Theme.accentText : Theme.text
        }
        Text {
            textFormat: Text.PlainText
            id: prText
            x: 26 + pr.indent; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - x - chev.width - (prSub.text ? prSub.implicitWidth + 10 : 0))
            text: pr.text
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 13
            color: pr.dim ? Theme.textDisabled : pr.hot ? Theme.accentText : Theme.text
        }
        Text {
            textFormat: Text.PlainText
            id: prSub
            anchors.right: chev.left; anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - prText.x - prText.implicitWidth - chev.width - 14)
            horizontalAlignment: Text.AlignRight
            text: pr.sub
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 11
            color: pr.hot ? Theme.accentText : Theme.textSecondary
        }
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; enabled: !pr.dim; onClicked: pr.clicked() }
        Item {
            id: chev
            anchors.right: parent.right
            width: pr.expander >= 0 ? 28 : 6; height: parent.height
            Glyph {
                visible: pr.expander >= 0
                anchors.centerIn: parent
                name: pr.expander === 1 ? "chevron.down" : "chevron.right"; size: 9
                color: pr.hot ? Theme.accentText : Theme.textSecondary
            }
            MouseArea { anchors.fill: parent; enabled: pr.expander >= 0; onClicked: pr.expand() }
        }
    }

    Component {
        id: vpn
        Column {
            id: vc
            width: parent ? parent.width : 308
            property string query: ""
            property var opened: ({})                     // country code -> expanded
            readonly property string q: query.trim().toLowerCase()
            readonly property var sel: Vpn.selected
            function has(s) { return (s || "").toLowerCase().includes(vc.q) }
            function cityOn(cc, c) { return (sel.kind === "city" || sel.kind === "host") && sel.cc === cc && sel.city === c }
            function toggleOpen(cc) { const o = Object.assign({}, vc.opened); o[cc] = !o[cc]; vc.opened = o }
            Component.onCompleted: {
                Vpn.refresh()
                if (sel.cc) { const o = {}; o[sel.cc] = true; vc.opened = o }
            }

            Header { title: "VPN"; hasSwitch: Vpn.status !== "down"; on: Vpn.wantsOn; onToggled: v => Vpn.setConnected(v) }

            // the service, with its state
            Item {
                width: parent.width; height: 42
                Rectangle {
                    id: vpnDot
                    x: 8; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: Vpn.connected ? Theme.selection : Vpn.busy ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.fillStrong
                    VpnBadge { anchors.centerIn: parent; size: 10; color: Vpn.connected ? Theme.accentText : Theme.text }
                }
                Column {
                    anchors.left: vpnDot.right; anchors.leftMargin: 9
                    anchors.right: parent.right; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    Text { text: "Mullvad VPN"; font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        text: Vpn.status === "error" && Vpn.errorText ? "Error: " + Vpn.errorText : Vpn.stateLabel
                        elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: 11
                        color: Vpn.status === "error" ? Theme.redText : Theme.textSecondary
                    }
                }
            }
            KV { visible: Vpn.wantsOn && Vpn.hostname !== ""; label: "Server"; value: Vpn.hostname }
            KV { visible: Vpn.wantsOn && Vpn.place !== ""; label: "Location"; value: Vpn.place }
            KV { visible: Vpn.wantsOn && Vpn.ip !== ""; label: "IP Address"; value: Vpn.ip }
            Item { width: 1; height: 4; visible: Vpn.wantsOn }

            Sep {}
            SectionHeader { text: "Server" }
            // search
            Item {
                width: parent.width; height: 32
                Rectangle {
                    x: 8; y: 2; width: parent.width - 16; height: 26; radius: 7
                    color: Theme.control
                    border.width: search.activeFocus ? 1 : 0
                    border.color: Theme.accent
                    Glyph {
                        id: searchGlyph
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        name: "magnifyingglass"; size: 11; color: Theme.textSecondary
                    }
                    TextInput {
                        id: search
                        anchors.left: searchGlyph.right; anchors.leftMargin: 6
                        anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.text
                        selectByMouse: true; selectionColor: Theme.selection; selectedTextColor: Theme.accentText
                        clip: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Search countries and cities"
                        onTextChanged: vc.query = text
                        Keys.onEscapePressed: { if (text) text = ""; else Shell.closePopup() }
                        Text {
                            visible: !search.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search countries and cities"
                            font: search.font; color: Theme.textSecondary
                        }
                    }
                }
            }

            Flickable {
                id: flick
                width: parent.width
                height: Math.min(list.implicitHeight, 300)
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: list
                    width: flick.width

                    PickRow {
                        visible: vc.q === ""
                        text: "Automatic"; sub: "Any location"
                        checked: vc.sel.kind === "any"
                        onClicked: Vpn.setAnywhere()
                    }
                    SectionHeader {
                        visible: customRep.count > 0 && Vpn.customLists.some(l => vc.has(l.name) || l.places.some(p => vc.has(p)))
                        text: "Custom Lists"
                    }
                    Repeater {
                        id: customRep
                        model: Vpn.customLists.filter(l => vc.q === "" || vc.has(l.name) || l.places.some(p => vc.has(p)))
                        PickRow {
                            required property var modelData
                            text: modelData.name
                            sub: modelData.relays.length ? modelData.relays.length + (modelData.relays.length === 1 ? " server · " : " servers · ") + modelData.places.join(", ")
                                : modelData.places.join(", ")
                            checked: vc.sel.kind === "list" && vc.sel.name === modelData.name
                            onClicked: Vpn.setCustomList(modelData.name)
                        }
                    }
                    SectionHeader { visible: Vpn.customLists.length > 0 || vc.q !== ""; text: "Locations" }
                    Item {
                        visible: !Vpn.relaysLoaded
                        width: parent.width; height: 26
                        Text { x: 26; anchors.verticalCenter: parent.verticalCenter; text: "Loading servers…"; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary }
                    }
                    Repeater {
                        // countries the ownership filter rules out entirely are left out (they could never connect)
                        model: Vpn.countries.filter(c => c.cities.some(ci => Vpn.usable(ci))
                            && (vc.q === "" || vc.has(c.name) || c.code === vc.q || c.cities.some(ci => vc.has(ci.name))))
                        Column {
                            id: cRow
                            required property var modelData
                            readonly property var country: modelData
                            readonly property bool usable: country.cities.some(ci => Vpn.usable(ci))
                            readonly property bool expanded: country.cities.length > 1 && (vc.q !== "" || !!vc.opened[country.code])
                            width: list.width
                            PickRow {
                                text: cRow.country.name
                                dim: !cRow.usable
                                sub: !cRow.usable ? "No matching servers"
                                    : !cRow.expanded && vc.sel.cc === cRow.country.code && vc.sel.kind !== "country"
                                        ? (cRow.country.cities.find(ci => ci.code === vc.sel.city) || { name: "" }).name : ""
                                checked: vc.sel.kind === "country" && vc.sel.cc === cRow.country.code
                                    || (cRow.country.cities.length === 1 && vc.cityOn(cRow.country.code, cRow.country.cities[0].code))
                                expander: cRow.country.cities.length > 1 && cRow.usable ? (cRow.expanded ? 1 : 0) : -1
                                onClicked: Vpn.setLocation(cRow.country.code, "")
                                onExpand: vc.toggleOpen(cRow.country.code)
                            }
                            Repeater {
                                model: cRow.expanded
                                    ? cRow.country.cities.filter(ci => vc.q === "" || vc.has(cRow.country.name) || vc.has(ci.name)) : []
                                PickRow {
                                    required property var modelData
                                    indent: 16
                                    text: modelData.name
                                    dim: !Vpn.usable(modelData)
                                    sub: dim ? (Vpn.ownership === "owned" ? "Rented only" : "Mullvad-owned only") : ""
                                    checked: vc.cityOn(cRow.country.code, modelData.code)
                                    onClicked: Vpn.setLocation(cRow.country.code, modelData.code)
                                }
                            }
                        }
                    }
                }
            }

            Sep {}
            Item {
                width: parent.width; height: 30
                Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "Auto-Connect"; font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                MacSwitch {
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    label: "Auto-Connect"
                    checked: Vpn.autoConnect
                    onToggled: v => Vpn.setAutoConnect(v)
                }
            }
            KV { label: "Lockdown Mode"; value: Vpn.lockdown ? "On" : "Off" }
            KV { label: "Local Network Sharing"; value: Vpn.lanSharing ? "On" : "Off" }
            KV { visible: Vpn.ownership !== "any"; label: "Servers"; value: Vpn.ownership === "owned" ? "Mullvad-owned only" : "Rented only" }
            Item { width: 1; height: 4 }
            Sep { visible: Vpn.wantsOn }
            MenuRow { visible: Vpn.wantsOn; text: "Reconnect"; onClicked: Vpn.reconnect() }
        }
    }
}
