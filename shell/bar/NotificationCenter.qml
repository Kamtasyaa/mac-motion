pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.config
import qs.services
import qs.widgets

// Notification Center (click the clock): notifications grouped by app, then widgets.
Item {
    id: root
    property real maxHeight: 900
    property var opened: ({})           // app → its stack is spread out
    implicitWidth: 356
    implicitHeight: Math.min(maxHeight, flick.contentHeight + 4)

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // words over the windows: on glass of their own, or they vanish over a window of their colour
        component Head: Rectangle {
            property alias text: headText.text
            property real maxWidth: 400
            width: Math.min(maxWidth, headText.implicitWidth + 20); height: 24; radius: 12
            color: Theme.popover
            Text {
                id: headText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.maxWidth - 20); elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text
            }
        }
        Column {
            id: col
            width: root.width
            spacing: 10

            Item {
                visible: Notifs.list.length > 0
                width: parent.width; height: 24
                Head { anchors.verticalCenter: parent.verticalCenter; text: "Notifications" }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                    width: clearText.implicitWidth + 18; height: 22; radius: 11
                    color: Theme.popover
                    activeFocusOnTab: true
                    Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { Notifs.clearAll(); ev.accepted = true } }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Clear all notifications"
                    Accessible.onPressAction: Notifs.clearAll()
                    FocusRing {}
                    Text { id: clearText; anchors.centerIn: parent; text: "Clear All"; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Medium; color: Theme.text }
                    MouseArea { anchors.fill: parent; onClicked: Notifs.clearAll() }
                }
            }

            Repeater {
                model: Notifs.groups
                Column {
                    id: pile
                    required property var modelData
                    readonly property bool open: modelData.items.length > 1 && !!root.opened[modelData.app]
                    width: col.width
                    spacing: 8
                    Item {
                        visible: pile.open
                        width: parent.width; height: 24
                        Head { anchors.verticalCenter: parent.verticalCenter; maxWidth: parent.width - less.width - 16; text: pile.modelData.app }
                        Rectangle {
                            id: less
                            anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                            width: lessText.implicitWidth + 18; height: 22; radius: 11
                            color: Theme.popover
                            function go() { const o = Object.assign({}, root.opened); delete o[pile.modelData.app]; root.opened = o }
                            activeFocusOnTab: true
                            Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { go(); ev.accepted = true } }
                            Accessible.role: Accessible.Button
                            Accessible.name: "Show less from " + pile.modelData.app
                            FocusRing {}
                            Text { id: lessText; anchors.centerIn: parent; text: "Show Less"; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Medium; color: Theme.text }
                            MouseArea { anchors.fill: parent; onClicked: less.go() }
                        }
                    }
                    Repeater {
                        model: pile.open ? pile.modelData.items : pile.modelData.items.slice(0, 1)
                        NotificationCard {
                            required property var modelData
                            width: col.width
                            item: modelData
                            stackCount: pile.open ? 1 : pile.modelData.items.length
                            onExpand: { const o = Object.assign({}, root.opened); o[pile.modelData.app] = true; root.opened = o }
                        }
                    }
                }
            }
            Head { visible: Notifs.list.length === 0; anchors.horizontalCenter: parent.horizontalCenter; text: "No Notifications" }

            // ---- widgets ----------------------------------------------------------------
            Row {
                spacing: 10
                CalendarWidget { width: (col.width - 10) / 2; height: (col.width - 10) / 2 }
                Popover {
                    width: (col.width - 10) / 2; height: (col.width - 10) / 2
                    radius: 22
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Text {
                            textFormat: Text.PlainText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(Clock.now, Settings.s.clock24 ? "HH:mm" : "h:mm")
                            font.family: Theme.fontRounded; font.pixelSize: 40; font.weight: Font.DemiBold
                            color: Theme.text
                        }
                        Text {
                            textFormat: Text.PlainText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(Clock.now, "dddd")
                            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
                            color: Theme.redText
                        }
                        Text {
                            textFormat: Text.PlainText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(Clock.now, "d MMMM yyyy")
                            font.family: Theme.font; font.pixelSize: 11
                            color: Theme.textSecondary
                        }
                    }
                }
            }

            Popover {
                visible: Sys.hasBattery || Sys.btDevices.some(d => d.batteryAvailable)
                width: col.width; height: 100
                radius: 22
                Row {
                    anchors.centerIn: parent
                    spacing: 26
                    Repeater {
                        model: {
                            const out = []
                            if (Sys.hasBattery) out.push({ name: Sys.about.model || "This Computer", level: Sys.batteryLevel, charging: Sys.charging, glyph: "display" })
                            for (const d of Sys.btDevices) if (d.batteryAvailable && d.connected) out.push({ name: d.name, level: d.battery, charging: false, glyph: "bluetooth" })
                            return out.slice(0, 4)
                        }
                        Column {
                            id: bc
                            required property var modelData
                            spacing: 6
                            Item {
                                width: 52; height: 52
                                Canvas {
                                    anchors.fill: parent
                                    property real lvl: bc.modelData.level
                                    property bool dark: Theme.dark
                                    onLvlChanged: requestPaint()
                                    onDarkChanged: requestPaint()
                                    onPaint: {
                                        const c = getContext("2d"); c.reset()
                                        c.lineWidth = 5; c.lineCap = "round"
                                        c.strokeStyle = Theme.dark ? "rgba(255,255,255,0.15)" : "rgba(0,0,0,0.1)"
                                        c.beginPath(); c.arc(26, 26, 22, 0, Math.PI * 2); c.stroke()
                                        c.strokeStyle = String(lvl <= 0.2 ? Theme.red : Theme.green)
                                        c.beginPath(); c.arc(26, 26, 22, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * lvl); c.stroke()
                                    }
                                }
                                Glyph { anchors.centerIn: parent; name: bc.modelData.charging ? "bolt.fill" : bc.modelData.glyph; size: 18; color: Theme.text }
                            }
                            Text {
                                textFormat: Text.PlainText
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Math.round(bc.modelData.level * 100) + "%"
                                font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.text
                            }
                        }
                    }
                }
            }
        }
    }
}
