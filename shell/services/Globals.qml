import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.config

// Hyprland binds reach the shell through global shortcuts: hl.dsp.global("orchard:<name>").
Item {
    component G: GlobalShortcut { appid: "orchard" }

    G { name: "spotlight";      onPressed: Shell.toggleSpotlight() }
    G { name: "emoji";          onPressed: Shell.openSpotlight("emoji") }
    G { name: "clipboard";      onPressed: Shell.spotlightOpen && Shell.spotlightQuery === "clipboard" ? Shell.spotlightOpen = false : Shell.openSpotlight("clipboard") }
    G { name: "launchpad";      onPressed: Shell.toggleLaunchpad() }
    G { name: "mission";        onPressed: Shell.toggleMission() }
    G { name: "appExpose";      onPressed: { Shell.exposeApp = Wm.activeClass; Shell.toggleMission() } }
    G { name: "switcherNext";   onPressed: Shell.switcherStep(1) }
    G { name: "switcherPrev";   onPressed: Shell.switcherStep(-1) }
    G { name: "switcherCommit"; onPressed: Shell.switcherCommit() }
    G { name: "switcherCancel"; onPressed: { if (Shell.switcherOpen) Shell.switcherOpen = false; else Shell.closeAll() } }
    G { name: "forceQuit";      onPressed: { Shell.closeAll(); Shell.forceQuitOpen = true } }
    G { name: "logout";         onPressed: Shell.confirm("logout") }
    G { name: "settings";       onPressed: Shell.openSettings("") }
    G { name: "dockKeys";       onPressed: { const on = !Shell.dockKeys; Shell.closeAll(); Shell.dockKeys = on } }
    G { name: "menuBar";        onPressed: Shell.focusMenuBar() }
    G { name: "toggleDock";     onPressed: Settings.s.dockAutohide = !Settings.s.dockAutohide }
    G { name: "screenshotBar";  onPressed: { Shell.closeAll(); Shell.screenshotBarOpen = true } }
    G { name: "hideApp";        onPressed: Wm.hideApp("") }
    G { name: "hideOthers";     onPressed: Wm.hideOthers("") }
    G { name: "minimize";       onPressed: Wm.minimize(null) }
    G { name: "controlCenter";  onPressed: Shell.togglePopup("cc", Shell.mainScreen, 0, 99999) }
    G { name: "notifications";  onPressed: Shell.togglePopup("nc", Shell.mainScreen, 0, 99999) }

    // Light/Dark reaches GTK, icons, Hyprland borders and Terminal windows too. Not before the settings
    // are read: until then the appearance is "auto", and by day a "light" ran against the real "dark"
    // and sometimes won in open Terminals.
    function applyAppearance() {
        if (Settings.loaded) Quickshell.execDetached([Shell.bin + "orchard", "appearance", Theme.dark ? "dark" : "light"])
    }
    Connections { target: Theme; function onDarkChanged() { applyAppearance() } }
    Connections { target: Settings; function onLoadedChanged() { idleSeen = idle; applyAppearance() } }
    Component.onCompleted: applyAppearance()

    // the switches Hyprland has a part in: window edges, title bars, double-click (hypr/orchard.lua)
    readonly property string look: "orchard_settings({ increaseContrast = " + Settings.s.increaseContrast + ", reduceTransparency = " + Settings.s.reduceTransparency
        + ", doubleClickZoom = " + Settings.s.doubleClickZoom + ", shakePointer = " + Settings.s.shakePointer + " })"
    onLookChanged: if (Settings.loaded) Quickshell.execDetached(["hyprctl", "eval", look])

    // Lock Screen's times: hypridle starts again with them, once the sliders are still
    readonly property string idle: Settings.s.lockAfterMinutes + " " + Settings.s.displayOffMinutes
    property string idleSeen: ""
    onIdleChanged: if (Settings.loaded) { if (idleSeen) idleLater.restart(); idleSeen = idle }
    Timer { id: idleLater; interval: 1500; onTriggered: Quickshell.execDetached([Shell.bin + "orchard", "idle", "apply"]) }

    // Reduce Motion for Hyprland's own part (windows, Spaces). Only says something once it was switched on:
    // otherwise the config decides
    function applyMotion() { Quickshell.execDetached(["hyprctl", "eval", "hl.config({ animations = { enabled = " + !Settings.s.reduceMotion + " } })"]) }
    property bool calmed: false
    readonly property bool calm: Settings.loaded && Settings.s.reduceMotion
    onCalmChanged: if (calm || calmed) { calmed = calm; applyMotion() }
    Connections { target: Hyprland; function onRawEvent(ev) { if (ev.name === "configreloaded" && calm) applyMotion() } }
}
