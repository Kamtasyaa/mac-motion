pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// Super+Shift+S: the screenshot toolbar at the bottom of the screen.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    visible: Shell.screenshotBarOpen && Shell.mainScreen === modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.rgba(0, 0, 0, 0.12)
    WlrLayershell.namespace: "orchard-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string mode: "region"           // screen | window | region | record
    property bool clipboard: false
    readonly property var modes: ["screen", "window", "region", "record"]
    function capture() {
        Shell.screenshotBarOpen = false
        const args = mode === "record" ? [Shell.bin + "orchard", "record"] : [Shell.bin + "orchard", "screenshot", mode]
        if (clipboard && mode !== "record") args.push("--clipboard")
        Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec \"$@\"", "sh"].concat(args))
    }
    readonly property string folder: Settings.s.screenshotDir || Settings.desktopDir
    function options() {
        const to = (name, dir) => ({ text: name, checked: !clipboard && folder === dir, action: () => { clipboard = false; Settings.s.screenshotDir = dir === Settings.desktopDir ? "" : dir } })
        return [{ header: true, text: "Save to" }, to("Desktop", Settings.desktopDir), to("Pictures", Settings.picturesDir + "/Screenshots"),
                { text: "Clipboard", checked: clipboard, action: () => clipboard = true }, { sep: true }, { header: true, text: "Options" },
                { text: "Show Floating Thumbnail", checked: Settings.s.screenshotThumbnail, action: () => Settings.s.screenshotThumbnail = !Settings.s.screenshotThumbnail }]
    }
    property bool menuOpen: false
    onVisibleChanged: { menuOpen = false; if (visible) keys.forceActiveFocus() }

    MouseArea { anchors.fill: parent; onClicked: if (win.menuOpen) win.menuOpen = false; else Shell.screenshotBarOpen = false }
    Item {
        id: keys
        anchors.fill: parent
        focus: win.visible
        Keys.onPressed: ev => {
            if (win.menuOpen && menu.item && ev.key !== Qt.Key_Escape) { if (!menu.item.key(ev)) return; ev.accepted = true; return }
            if (ev.key === Qt.Key_Escape) { if (win.menuOpen) win.menuOpen = false; else Shell.screenshotBarOpen = false }
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) win.capture()
            else if (ev.key === Qt.Key_Left || ev.key === Qt.Key_Right) {
                const n = win.modes.length
                win.mode = win.modes[(win.modes.indexOf(win.mode) + (ev.key === Qt.Key_Right ? 1 : n - 1)) % n]
            } else return
            ev.accepted = true
        }

        Popover {
            id: panel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 110
            width: bar.implicitWidth + 16; height: 52
            radius: 16
            tint: Theme.menu
            MouseArea { anchors.fill: parent }
            Row {
                id: bar
                x: 8; anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                component Btn: Rectangle {
                    id: b
                    property string glyph
                    property string label
                    property bool on: false
                    signal clicked()
                    width: 40; height: 36; radius: 8
                    color: on ? Theme.fillStrong : (bm.containsMouse ? Theme.fill : "transparent")
                    border.width: on && Theme.strong ? 1 : 0; border.color: Theme.controlBorder
                    activeFocusOnTab: true
                    Keys.onSpacePressed: clicked()
                    Accessible.role: Accessible.Button
                    Accessible.name: label
                    Accessible.checked: on
                    Accessible.onPressAction: clicked()
                    FocusRing {}
                    Glyph { anchors.centerIn: parent; name: b.glyph; size: 20; color: Theme.text }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
                    Tip { text: b.label }
                }
                component Line: Rectangle { width: 1; height: 28; anchors.verticalCenter: parent.verticalCenter; color: Theme.separator }
                Btn { glyph: "xmark"; label: "Close"; onClicked: Shell.screenshotBarOpen = false }
                Line {}
                Btn { glyph: "display"; label: "Capture Entire Screen"; on: win.mode === "screen"; onClicked: win.mode = "screen" }
                Btn { glyph: "macwindow"; label: "Capture Selected Window"; on: win.mode === "window"; onClicked: win.mode = "window" }
                Btn { glyph: "selection"; label: "Capture Selected Portion"; on: win.mode === "region"; onClicked: win.mode = "region" }
                Line {}
                Btn { glyph: "record.circle"; label: Shell.recording ? "Stop Recording" : "Record Entire Screen"; on: win.mode === "record"; onClicked: win.mode = "record" }
                Line {}
                Rectangle {
                    id: opt
                    width: optText.implicitWidth + 40; height: 36; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: om.containsMouse || win.menuOpen ? Theme.fill : "transparent"
                    enabled: win.mode !== "record"; opacity: enabled ? 1 : 0.4
                    activeFocusOnTab: true
                    Keys.onSpacePressed: win.menuOpen = !win.menuOpen
                    Accessible.role: Accessible.ButtonMenu
                    Accessible.name: "Options"
                    FocusRing {}
                    Text { id: optText; x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Options"; font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                    Glyph { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "chevron.down"; size: 9; color: Theme.textSecondary }
                    MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; onClicked: win.menuOpen = !win.menuOpen }
                }
                Rectangle {
                    width: capText.implicitWidth + 28; height: 32; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.selection
                    activeFocusOnTab: true
                    Keys.onSpacePressed: win.capture()
                    Accessible.role: Accessible.Button
                    Accessible.name: capText.text
                    Accessible.onPressAction: win.capture()
                    FocusRing {}
                    Text { textFormat: Text.PlainText; id: capText; anchors.centerIn: parent; text: win.mode !== "record" ? "Capture" : Shell.recording ? "Stop" : "Record"; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium; color: Theme.accentText }
                    MouseArea { anchors.fill: parent; onClicked: win.capture() }
                }
            }
        }
        Loader {
            id: menu
            active: win.menuOpen
            x: active && item ? Math.min(opt.mapToItem(keys, 0, 0).x, keys.width - item.width - 8) : 0
            y: active && item ? panel.y - item.height - 8 : 0
            sourceComponent: MacMenu { items: win.options(); onDone: win.menuOpen = false }
        }
    }
}
