import QtQuick
import Quickshell.Wayland
import qs.services

// The menu bar and Dock come up over a fullscreen game or video only while you're tabbed out of it.
// `lifted` is the layer to be on. Hyprland moves a shown surface between layers, but only with its
// next frame, and one it hides under a fullscreen window gets none: that one alone is taken down and
// put up again (`remapping`). Doing that every time left the screen without Dock and bar for a second.
Item {
    id: root
    required property var screen
    readonly property bool wanted: Wm.fullscreenBehind(screen)
    property bool lifted: false
    property bool remapping: false
    readonly property int level: lifted ? WlrLayer.Overlay : WlrLayer.Top
    width: 1; height: 1
    // focus and the window list arrive one after the other: it has to hold for a moment
    onWantedChanged: hold.restart()
    Timer {
        id: hold
        interval: 100
        onTriggered: {
            if (root.lifted === root.wanted) return
            root.lifted = root.wanted
            root.drew = false
            stuck.restart()
        }
    }
    property bool drew: false
    Connections {
        target: root.Window.window
        enabled: stuck.running
        function onAfterAnimating() { root.drew = true }
    }
    Timer { id: stuck; interval: 80; onTriggered: if (!root.drew) { root.remapping = true; back.restart() } }
    Timer { id: back; interval: 30; onTriggered: root.remapping = false }
    // a still picture has no next frame: one all but invisible pixel changes
    Rectangle { anchors.fill: parent; color: "black"; opacity: root.lifted ? 0.004 : 0.008 }
}
