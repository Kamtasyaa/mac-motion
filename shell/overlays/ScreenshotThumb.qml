pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// The floating thumbnail after a screenshot: bottom right for a few seconds; click to mark it up,
// swipe it right to dismiss.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    property bool shown: false
    visible: (shown || xSpring.running) && Shell.mainScreen === modelData
    anchors { bottom: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 260
    implicitHeight: 200
    color: "transparent"
    WlrLayershell.namespace: "orchard-banner"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region { item: card }

    Connections {
        target: Shell
        function onShotSerialChanged() {
            if (!Settings.s.screenshotThumbnail) return
            img.source = ""
            img.source = "file://" + Shell.shot
            if (!win.shown && !xSpring.running) xSpring.value = 270
            win.shown = true
            xSpring.go()
            hide.restart()
        }
    }
    // it waits while the pointer is on it
    Timer { id: hide; interval: 5000; onTriggered: if (over.hovered) restart(); else win.shown = false }
    Spring { id: xSpring; initial: 270; target: win.shown ? 260 - card.width - 16 : 270; spec: Motion.spec("thumb.slide"); epsilon: 0.3 }

    Rectangle {
        id: card
        x: xSpring.value
        y: 200 - height - 16
        width: 200
        height: img.status === Image.Ready ? Math.min(160, width * img.implicitHeight / Math.max(1, img.implicitWidth)) : 120
        radius: 10
        color: "white"
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.2)
        clip: true
        Image {
            id: img
            anchors.fill: parent
            anchors.margins: 3
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(400, 400)
            asynchronous: true
        }
        HoverHandler { id: over }
        Accessible.role: Accessible.Button
        Accessible.name: "Screenshot saved. Open it"
        // stuck to the pointer; thrown to the right (or past half-way) it leaves with that speed
        DragHandler {
            id: swipe
            target: null
            yAxis.enabled: false
            property real x0: 0
            onActiveChanged: {
                if (active) { x0 = xSpring.value; hide.stop(); return }
                const v = centroid.velocity.x
                if (xSpring.value + v * 0.15 > 120) win.shown = false
                else hide.restart()
                xSpring.from(xSpring.value, v)
            }
            onActiveTranslationChanged: if (active) { xSpring.stop(); xSpring.velocity = 0; xSpring.value = Math.max(20, x0 + activeTranslation.x) }
        }
        TapHandler {
            onTapped: {
                win.shown = false
                Quickshell.execDetached(["sh", "-c", "command -v satty >/dev/null && exec satty -f \"$1\" --output-filename \"$1\" || exec xdg-open \"$1\"", "sh", Shell.shot])
            }
        }
    }
}
