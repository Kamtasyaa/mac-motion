pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.config
import qs.motion

// The Dock's side of the mac-motion plugin (plugins/mac-motion): windows pour into their tile and
// back with their live content, and can be turned around at any moment. Without the plugin
// (`available` false: not built, or built for another Hyprland) overlays/MinimizeFx.qml does it.
Singleton {
    id: root
    property bool available: false
    // address → { restore, landed, shown }; `rev` makes bindings follow
    property var flights: ({})
    property int rev: 0
    // the plugin is drawing the window: its tile must not
    function drawn(address) { rev; const f = flights[address]; return !!f && f.shown && !f.landed }
    function restoring(address) { rev; const f = flights[address]; return !!f && f.restore }

    function start(c, restore, workspace) {
        if (!available) return false
        const monId = restore && Wm.minFrom[c.address] ? Wm.minFrom[c.address].monitor : c.monitor
        const mon = Hyprland.monitors.values.find(m => m.id === monId)
        const dock = mon ? Shell.docks[mon.name] : null
        if (!dock || !dock.visible) return false
        const t = dock.liveTarget(c.address) || dock.minTarget(c.address, restore)
        if (!dock.revealed) t.y += t.w                  // a hidden Dock: all the way below the screen
        // the tile stays until the flying window is on screen (restore), and doesn't show before it
        // has landed (minimise)
        const old = flights[c.address]
        flights[c.address] = { restore: restore, landed: false, shown: !restore || !!old && !old.landed, screen: mon.name, sent: "" }
        rev++
        ask((restore ? "restore " : "minimize ") + [c.address, (mon.x + t.x).toFixed(2), (mon.y + t.y).toFixed(2), t.w.toFixed(2),
             restore ? workspace : Wm.minimizedWs, Settings.s.dockMinimizeEffect === "scale" || Settings.s.reduceMotion ? "scale" : "genie"].join(" "))
        return true
    }
    function drop(address) { if (flights[address]) { delete flights[address]; rev++ } }

    // the Dock makes room, magnifies, hides: keep telling the plugin where the tile is
    FrameAnimation {
        running: { root.rev; return Object.values(root.flights).some(f => !f.landed && !f.over) && root.available }
        onTriggered: {
            for (const a in root.flights) {
                const f = root.flights[a], dock = Shell.docks[f.screen]
                const t = dock && !f.landed && !f.over ? dock.liveTarget(a) : null
                const mon = Hyprland.monitors.values.find(m => m.name === f.screen)
                if (!t || !mon) continue
                const at = [(mon.x + t.x).toFixed(1), (mon.y + t.y).toFixed(1), t.w.toFixed(1)].join(" ")
                if (at === f.sent) continue
                f.sent = at
                root.ask("target " + a + " " + at)
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "configreloaded") root.ping()
            if (ev.name !== "macmotion") return
            const [what, a, path] = String(ev.data).split(",")
            const f = root.flights[a]
            if (what === "pong") root.available = true
            else if (what === "failed") {           // do it without the show
                console.warn("mac-motion: " + ev.data)
                const c = Wm.clients.find(w => w.address === a)
                const restore = f ? f.restore : false
                root.drop(a)
                if (c) Wm.moveNow(c, restore)
            }
            else if (what === "thumb") Shell.setMinShot(a, { url: "file://" + path })
            else if (what === "flying" && f) { f.shown = true; root.rev++ }
            else if (what === "landed" && f) {
                f.landed = true
                root.rev++
                // the tile is in the Dock's next frame; the flying picture goes once that one is up
                const dock = Shell.docks[f.screen]
                if (dock && dock.revealed) { root.waiting.push(a); shownSoon.begin() }
                else root.release(a)
            }
            else if ((what === "restored" || what === "gone") && f) { f.over = true; root.rev++; sweep.restart() }
        }
    }
    // the window is back, but its tile leaves only once the client list says so: hidden until then
    Connections {
        target: Wm
        function onClientsChanged() { root.tidy(false) }
    }
    Timer { id: sweep; interval: 1500; onTriggered: root.tidy(true) }
    function tidy(all) {
        for (const a of Object.keys(flights)) {
            if (!flights[a].over || !all && Wm.clients.some(c => c.address === a && Wm.isMinimized(c))) continue
            drop(a)
            Shell.dropMinShot(a)
        }
    }
    property var waiting: []
    AfterFrames { id: shownSoon; onDone: { const w = root.waiting; root.waiting = []; for (const a of w) root.release(a) } }
    function release(a) {
        const f = flights[a]
        if (!f || !f.landed) return             // turned around meanwhile
        drop(a)
        ask("release " + a)
    }

    function ask(what) { Hyprland.dispatch("hl.plugin.mac_motion.send(" + JSON.stringify(what) + ")") }
    // without the plugin Hyprland answers with an error and nothing comes back: not available
    function ping() {
        available = false
        silent.restart()
        Hyprland.dispatch("hl.plugin.mac_motion and hl.plugin.mac_motion.send(\"hello\") or hl.dsp.no_op()")
    }
    // the plugin is gone, and whatever it was drawing with it
    Timer { id: silent; interval: 400; onTriggered: if (!root.available) { root.flights = ({}); root.rev++ } }
    Component.onCompleted: ping()
}
