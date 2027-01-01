pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Tahoe's volume / brightness HUD: a small glass module under the menu bar, top right.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    property bool shown: false
    visible: (shown || slide.running) && Shell.mainScreen === modelData
    anchors { top: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 320
    implicitHeight: 90
    color: "transparent"
    WlrLayershell.namespace: "orchard-banner"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region {}

    Connections {
        target: Shell
        function onOsdSerialChanged() { win.shown = true; hide.restart() }
    }
    Timer { id: hide; interval: 1600; onTriggered: win.shown = false }
    // drops out from behind the top edge and goes back there; a second press on its way out turns it around
    Spring { id: slide; initial: 1; target: win.shown ? 0 : 1; spec: Motion.spec("osd.slide"); epsilon: 0.003 }

    readonly property string kind: Shell.osd
    Popover {
        x: 8; y: Theme.barHeight + 6 - (Theme.barHeight + 6 + 62 + 4) * slide.value
        width: 296; height: 62
        radius: 20
        tint: Theme.menu
        Text {
            textFormat: Text.PlainText
            x: 16; y: 9
            text: ({ volume: "Sound", mic: "Microphone", keyboard: "Keyboard Brightness" })[win.kind] || "Display"
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            textFormat: Text.PlainText
            anchors.right: parent.right; anchors.rightMargin: 16; y: 9
            visible: text !== ""
            text: win.kind === "mic" ? (Sys.micMuted ? "Off" : "On") : win.kind === "volume" && Sys.muted ? "Muted" : ""
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.textSecondary
        }
        MacSlider {
            x: 16; y: 30; width: parent.width - 32
            trackHeight: 20
            glyph: win.kind === "volume" ? Sys.volumeIcon : win.kind === "mic" ? (Sys.micMuted ? "mic.slash" : "mic") : win.kind === "keyboard" ? "keyboard" : "sun.max"
            value: win.kind === "volume" ? (Sys.muted ? 0 : Sys.volume) : win.kind === "mic" ? (Sys.micMuted ? 0 : Sys.micLevel) : win.kind === "keyboard" ? Sys.keyLight : Sys.brightness
        }
    }
}
