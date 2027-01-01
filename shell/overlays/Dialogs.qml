pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// System alerts (Shut Down / Restart / Log Out / Empty Bin / switch desktop) and the
// Force Quit Applications window.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    visible: (Shell.dialog !== "" || Shell.forceQuitOpen) && Shell.mainScreen === modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Shell.dialog !== "" ? Qt.rgba(0, 0, 0, Theme.glassPlugin ? 0.15 : 0.18) : "transparent"   // under the glass cut-off in hypr/orchard.lua
    WlrLayershell.namespace: "orchard-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property var spec: ({
        shutdown:   { title: "Are you sure you want to shut down your computer now?", verb: "Shut Down", auto: "shut down", act: () => Shell.power("shutdown") },
        restart:    { title: "Are you sure you want to restart your computer now?", verb: "Restart", auto: "restart", act: () => Shell.power("restart") },
        logout:     { title: "Are you sure you want to quit all applications and log out now?", verb: "Log Out", auto: "log you out", act: () => Shell.power("logout") },
        emptytrash: { title: "Are you sure you want to permanently erase the items in the Bin?", body: "You can’t undo this action.", verb: "Empty Bin", act: () => Trash.empty() },
        forcequit:  { title: "Do you want to force “" + Apps.nameFor(killing) + "” to quit?", body: "You will lose any unsaved changes.", verb: "Force Quit", icon: killing ? Apps.iconFor(killing) : "",
                      act: () => { for (const w of Wm.windowsOf(killing)) Wm.forceQuit(w) } },
        "switch":   { title: "Switch to your " + Shell.otherRiceLabel + " desktop?", body: "Your windows stay open. You can come back to this desktop the same way.", verb: "Switch", act: () => Shell.switchRice() }
    })
    readonly property var cur: Shell.dialog === "ask" ? Shell.question : spec[Shell.dialog] || null
    property int left: 60
    property string killing: ""             // Force Quit asks once more, by name
    onVisibleChanged: if (visible) { left = 60; killing = ""; keys.forceActiveFocus(); openSpring.from(0) }
    readonly property real grow: Motion.spec("dialog.open").from || 1
    readonly property real pop: grow + (1 - grow) * openSpring.value
    Spring { id: openSpring; target: 1; spec: Motion.spec("dialog.open"); epsilon: 0.002 }
    Timer {
        running: win.visible && win.cur !== null && !!win.cur.auto
        interval: 1000; repeat: true
        onTriggered: { win.left--; if (win.left <= 0) win.accept() }
    }
    readonly property bool tells: cur !== null && !cur.act      // nothing to decide, only something to know
    function accept() { const c = cur; if (c && c.act) c.act(); Shell.dialog = ""; keys.forceActiveFocus() }
    function cancel() { if (Shell.dialog !== "") Shell.dialog = ""; else Shell.forceQuitOpen = false; keys.forceActiveFocus() }

    Item {
        id: keys
        anchors.fill: parent
        focus: win.visible
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) win.cancel()
            else if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && win.cur) win.accept()
            else if (Shell.forceQuitOpen && !win.cur) {
                if (ev.key === Qt.Key_Down) fq.pick = Math.min(fq.apps.length - 1, fq.pick + 1)
                else if (ev.key === Qt.Key_Up) fq.pick = Math.max(0, fq.pick - 1)
                else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) fq.quit()
            }
        }
    MouseArea { anchors.fill: parent; onClicked: if (Shell.forceQuitOpen && Shell.dialog === "") Shell.forceQuitOpen = false }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool primary: false
        signal clicked()
        height: 28; radius: 14
        color: primary ? Theme.selection : Theme.fillStrong
        activeFocusOnTab: true
        Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { pill.clicked(); ev.accepted = true } }
        Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
        Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        FocusRing {}
        border.width: Theme.strong && !primary ? 1 : 0
        border.color: Theme.controlBorder
        scale: pillM.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            color: pillM.pressed ? "black" : "white"
            opacity: pillM.pressed ? 0.14 : pillM.containsMouse ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        }
        Text { textFormat: Text.PlainText; anchors.centerIn: parent; text: pill.text; font.family: Theme.font; font.pixelSize: 13; font.weight: pill.primary ? Font.Medium : Font.Normal; color: pill.primary ? Theme.accentText : Theme.text }
        MouseArea { id: pillM; anchors.fill: parent; hoverEnabled: true; onClicked: pill.clicked() }
    }

    // ---- alert ----------------------------------------------------------------------------
    Popover {
        visible: win.cur !== null
        z: 2
        Accessible.role: Accessible.AlertMessage
        Accessible.name: win.cur ? win.cur.title : ""
        scale: win.pop
        anchors.centerIn: parent
        width: 280
        height: alertCol.implicitHeight + 36
        radius: 24
        tint: Theme.menu
        shadowStrength: Theme.glassPlugin ? 0 : 1   // dimming and shadow together would count as glass
        MouseArea { anchors.fill: parent }
        Column {
            id: alertCol
            x: 18; y: 20
            width: parent.width - 36
            spacing: 10
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64; height: 64
                source: win.cur && win.cur.icon ? win.cur.icon : Apps.icon(Shell.dialog === "emptytrash" ? "user-trash-full" : "preferences-system")
                sourceSize: Qt.size(128, 128)
            }
            Text {
                textFormat: Text.PlainText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: win.cur ? win.cur.title : ""
                font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                color: Theme.text
            }
            Text {
                textFormat: Text.PlainText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: !win.cur ? "" : win.cur.auto ? "If you do nothing, the computer will " + win.cur.auto + " automatically in " + win.left + " seconds." : (win.cur.body || "")
                font.family: Theme.font; font.pixelSize: 11
                color: Theme.text
            }
            Item { width: 1; height: 2 }
            Row {
                width: parent.width
                spacing: 8
                Pill { visible: !win.tells; width: (parent.width - 8) / 2; text: "Cancel"; onClicked: win.cancel() }
                // not red: it is what was asked for a moment ago (alerts.md: red is for what nobody chose)
                Pill { width: win.tells ? parent.width : (parent.width - 8) / 2; primary: true; text: win.tells ? "OK" : win.cur ? win.cur.verb : ""; onClicked: win.accept() }
            }
        }
    }

    // ---- Force Quit Applications ------------------------------------------------------------
    Popover {
        visible: Shell.forceQuitOpen
        scale: win.pop
        anchors.centerIn: parent
        width: 380; height: 420
        radius: Theme.windowRadius
        tint: Theme.dark ? Qt.rgba(0.16, 0.16, 0.17, 0.92) : Qt.rgba(0.96, 0.96, 0.96, 0.94)
        MouseArea { anchors.fill: parent }
        property int pick: 0
        readonly property var apps: Wm.runningClasses
        id: fq
        TrafficLights { x: 14; y: 14; canMinimize: false; canZoom: false; onCloseClicked: Shell.forceQuitOpen = false }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; y: 12
            text: "Force Quit Applications"
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text
        }
        Text {
            x: 20; y: 44; width: parent.width - 40
            wrapMode: Text.Wrap
            text: "If an app doesn’t respond for a while, select its name and click Force Quit."
            font.family: Theme.font; font.pixelSize: 12; color: Theme.text
        }
        Rectangle {
            x: 20; y: 84; width: parent.width - 40; height: 270
            radius: 6
            color: Theme.dark ? "#1e1e1e" : "white"
            border.width: 1; border.color: Theme.controlBorder
            clip: true
            ListView {
                id: fqList
                anchors.fill: parent; anchors.margins: 4
                model: fq.apps
                boundsBehavior: Flickable.StopAtBounds
                Text { visible: fqList.count === 0; anchors.centerIn: parent; text: "No Open Applications"; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary }
                delegate: Rectangle {
                    id: fr
                    required property string modelData
                    required property int index
                    width: ListView.view.width; height: 26; radius: 5
                    color: fq.pick === index ? Theme.selection : "transparent"
                    Accessible.role: Accessible.ListItem
                    Accessible.name: Apps.nameFor(modelData)
                    Accessible.selected: fq.pick === index
                    Image {
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 18; height: 18
                        source: Apps.iconFor(fr.modelData); sourceSize: Qt.size(36, 36)
                    }
                    Text {
                        textFormat: Text.PlainText
                        x: 30; anchors.verticalCenter: parent.verticalCenter
                        text: Apps.nameFor(fr.modelData)
                        font.family: Theme.font; font.pixelSize: 13
                        color: fq.pick === fr.index ? Theme.accentText : Theme.text
                    }
                    MouseArea { anchors.fill: parent; onClicked: fq.pick = fr.index }
                }
            }
        }
        Text {
            x: 20; y: 366
            text: "You can open this window by pressing Ctrl+Shift+Esc."
            font.family: Theme.font; font.pixelSize: 11; color: Theme.textSecondary
        }
        Pill {
            anchors.right: parent.right; anchors.rightMargin: 20; y: 381
            width: 96; primary: true; text: "Force Quit"
            enabled: fq.apps.length > 0; opacity: enabled ? 1 : 0.4
            onClicked: fq.quit()
        }
        function quit() {
            const cls = fq.apps[Math.min(fq.pick, fq.apps.length - 1)]
            if (!cls) return
            win.killing = cls
            Shell.dialog = "forcequit"
        }
    }
    }
}
