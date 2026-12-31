import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Measuring only, loaded when MAC_MOTION_PROBE is set: writes one CSV line per presented Dock frame.
//   ipc call probe start <file> · ipc call probe stop
Scope {
    id: root
    property var rows: []
    property bool on: false
    readonly property var dock: Shell.docks[Quickshell.screens[0].name] ?? null
    FileView { id: out; blockWrites: true; atomicWrites: false }
    IpcHandler {
        target: "probe"
        function start(file: string): void { out.path = file; root.rows = []; root.on = true }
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
        target: root.on && root.dock ? root.dock.probeWindow() : null
        function onFrameSwapped() {
            const s = root.dock.probeState()
            root.rows.push([Date.now()].concat(s).join(","))
        }
    }
}
