import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Measuring only, loaded when MAC_MOTION_PROBE is set: writes one CSV line per presented frame of a window.
//   ipc call probe start <dock|fx|mission|launchpad|banners> <file> · ipc call probe stop
Scope {
    id: root
    property var rows: []
    property bool on: false
    property var win: null
    readonly property var dock: Shell.docks[Quickshell.screens[0].name] ?? null
    FileView { id: out; blockWrites: true; atomicWrites: false }
    IpcHandler {
        target: "probe"
        function start(what: string, file: string): void { out.path = file; root.rows = []; root.win = Shell.probed[what]; root.on = true }
        function mission(on: bool): void { if (Shell.missionOpen !== on) Shell.toggleMission() }
        function launchpad(on: bool): void { if (Shell.launchpadOpen !== on) Shell.toggleLaunchpad() }
        function popup(id: string, x: real): void { Shell.openPopup(id, Quickshell.screens[0], x, x + 30, null) }
        function closePopup(): void { Shell.closePopup() }
        // what is open and chosen, for the tests that only have keys
        function state(): string {
            const d = Shell.probed["desktop"], m = Shell.probed["mission"]
            return JSON.stringify({ popup: Shell.popup, dialog: Shell.dialog, title: Shell.question ? Shell.question.title : "", look: Shell.quickLook ? Shell.quickLook.name : "",
                mission: Shell.missionOpen, pick: m ? m.pick : "", launchpad: Shell.launchpadOpen, spotlight: Shell.spotlightOpen, settings: Shell.settingsOpen, pane: Shell.settingsPane,
                forceQuit: Shell.forceQuitOpen, dockKeys: Shell.dockKeys, banners: Notifs.banners.length, notes: Notifs.list.map(n => n.title), undo: d && d.undo ? d.undo.what : "", selected: d ? d.selectedPaths().map(p => p.split("/").pop()) : [] })
        }
        // the desktop's right-click menu, on a file or (no name) on the wallpaper; and its Sort By
        function deskMenu(name: string): void { Shell.probed["desktop"].probeMenu(name) }
        function deskSort(key: string): string { const d = Shell.probed["desktop"]; if (key === "name") d.cleanUp(); else d.sortBy(key); return Object.keys(d.layout).sort((a, b) => d.layout[a][0] - d.layout[b][0] || d.layout[a][1] - d.layout[b][1]).join(" | ") }
        function stop(): void { root.on = false; out.setText(root.rows.join("\n") + "\n") }
        function revealed(on: bool): void { root.dock.revealed = on }
        // a drag as the tile would report it: press on tile i, move by (dx, dy) in steps, let go
        function drag(i: int, dx: real, dy: real, cancel: bool): void {
            const t = root.dock.probeTiles()[i], c = t.iconCentre()
            root.dock.dragStart(i, c.x, c.y, 0, 0)
            let k = 0
            const step = () => {
                if (++k <= 15) { root.dock.dragMove(c.x + dx * k / 15, c.y + dy * k / 15); mover.fn = step; mover.restart() }
                else root.dock.dragEnd(cancel)
            }
            step()
        }
        function order(): string { return root.dock.items.map(x => x.id).join(" ") }
        function bounce(i: int): void { root.dock.probeTiles()[i].bounce() }
        function stopBounce(i: int): void { root.dock.probeTiles()[i].stopBounce() }
    }
    Timer { id: mover; interval: 16; property var fn: null; onTriggered: fn() }
    Connections {
        target: root.on && root.win ? root.win.contentItem.Window.window : null
        function onFrameSwapped() {
            const s = root.win.probeState().map(v => typeof v === "number" ? v.toFixed(3) : v)
            root.rows.push([Date.now()].concat(s).join(","))
        }
    }
}
