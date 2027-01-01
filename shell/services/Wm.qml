pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.config

// Windows and apps as macOS sees them: a list of clients (hyprctl clients -j, refreshed on
// every Hyprland event), the frontmost app, and the window actions behind the menus,
// traffic lights, Dock and keyboard shortcuts. Hyprland is driven through its Lua dispatchers.
Singleton {
    id: root

    property var clients: []
    property string activeAddress: ""
    readonly property var activeClient: clients.find(c => c.address === activeAddress) ?? null
    readonly property string activeClass: activeClient ? activeClient["class"] : ""
    // Hidden and minimised windows live on these special workspaces.
    readonly property string hiddenWs: "special:orchard-hidden"
    readonly property string minimizedWs: "special:orchard-minimized"
    property int focusedWorkspace: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    property var workspaces: []

    // ---- title bars ------------------------------------------------------------------------
    // drawn by Hyprland (hyprbars), so pictures of a window come without one. Who has one and what it looks like:
    // keep the same as TITLE BARS in hypr/orchard.lua
    readonly property int titleBarHeight: 28
    readonly property var ownBar: /^(vivaldi.*|chromium|google-chrome.*|brave-browser|firefox|librewolf|zen.*|discord|vesktop|com.t3tools.T3Code|code|code-oss|Code|cursor|steam|org.quickshell|quickshell|org.gnome.*|com.mitchellh.ghostty)$/
    function hasTitleBar(c) { return !!c && !(c.fullscreen > 1) && !ownBar.test(c["class"]) }
    function titleBarColor(c) {
        if (/^(kitty|dev\.hearth\.Hearth)$/.test(c["class"]) && !Theme.solid) return Theme.dark ? Qt.rgba(0.118, 0.118, 0.118, 0.95) : Qt.rgba(1, 1, 1, 0.95)   // no blur behind it here: nearly solid
        return Theme.dark ? "#2c2c2e" : "#ececec"
    }

    // ---- live client list ------------------------------------------------------------------
    function refresh() { refreshTimer.restart() }
    // without waiting for more to come. Hyprland says nothing when a window was only dragged or resized,
    // so whoever draws windows where they are asks first; `listed` counts the answers
    property int listed: 0
    function refreshNow() { refreshTimer.stop(); clientsProc.running = true; wsProc.running = true }
    // Everything floats on a Mac. A window can still end up tiled (it was on a special workspace
    // when orchard came in, or came back from one), and Hyprland draws every floating window over
    // every tiled one, so clicking it would never bring it to the front: float it.
    onClientsChanged: {
        for (const c of clients)
            if (!c.floating && !(c.fullscreen > 0) && c.workspace && c.workspace.id > 0)
                dispatch("hl.dsp.window.float({ action = \"enable\", window = " + sel(c.address) + " })")
    }
    Timer { id: refreshTimer; interval: 40; onTriggered: { clientsProc.running = true; wsProc.running = true } }
    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.clients = JSON.parse(text).filter(c => c.mapped && c["class"] !== "" && !c.title.startsWith("orchard-"))
                } catch (e) {}
                root.listed++
            }
        }
    }
    Process {
        id: activeProc
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.activeAddress = JSON.parse(text).address || "" } catch (e) { root.activeAddress = "" }
            }
        }
    }
    Process {
        id: wsProc
        command: ["hyprctl", "workspaces", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.workspaces = JSON.parse(text).filter(w => w.id > 0).sort((a, b) => a.id - b.id) } catch (e) {}
            }
        }
    }
    Component.onCompleted: { refresh(); activeProc.running = true }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            const n = ev.name
            if (n === "activewindowv2") {
                const a = ev.data
                root.activeAddress = (a && a !== ",") ? (a.startsWith("0x") ? a : "0x" + a) : ""
            }
            // an app's own minimise button (xdg-toplevel / X11 request): "ADDRESS,1"
            if (n === "minimized") {
                const [addr, on] = String(ev.data).split(",")
                if (on === "1" && addr) root.minimize({ address: addr.startsWith("0x") ? addr : "0x" + addr })
            }
            // an app asks for the focus: its notification was clicked, a link opened in it
            if (n === "urgent" && ev.data) root.summon(String(ev.data).startsWith("0x") ? ev.data : "0x" + ev.data)
            if (n === "activespecial") root.specialShown(String(ev.data).split(",")[0])
            if (["openwindow", "closewindow", "movewindowv2", "windowtitlev2", "changefloatingmode",
                 "fullscreen", "activewindowv2", "workspacev2", "createworkspacev2", "destroyworkspacev2",
                 "activespecial", "minimized", "pin", "focusedmonv2"].includes(n))
                root.refresh()
        }
    }

    // A real fullscreen window (a game, a video) on this screen's current workspace that you've
    // switched away from. The menu bar and Dock then come up over it, so they can be used while it runs.
    // Maximised (fullscreen mode 1, a Mac zoom) doesn't count.
    function fullscreenBehind(screen) {
        const m = Hyprland.monitorFor(screen)
        const ws = m && m.activeWorkspace ? m.activeWorkspace.id : null
        if (ws === null) return false
        return clients.some(c => c.fullscreen === 2 && c.workspace.id === ws && c.address !== activeAddress)
    }

    // ---- app helpers -----------------------------------------------------------------------
    function windowsOf(cls) { return clients.filter(c => c["class"] === cls) }
    function visibleWindowsOf(cls) {
        return windowsOf(cls).filter(c => !c.workspace.name.startsWith("special:orchard-"))
    }
    function isHidden(c) { return c.workspace.name === hiddenWs }
    function isMinimized(c) { return c.workspace.name === minimizedWs }
    // Running apps in the order their first window opened (the Dock's order on macOS).
    readonly property var runningClasses: {
        const seen = []
        for (const c of clients.slice().sort((a, b) => (a.pid - b.pid)))
            if (!seen.includes(c["class"])) seen.push(c["class"])
        return seen
    }

    // ---- dispatch --------------------------------------------------------------------------
    function q(s) { return JSON.stringify(String(s)) }              // Lua string literal
    function dispatch(lua) { Hyprland.dispatch(lua) }
    function sel(addr) { return q("address:" + addr) }

    function exec(cmd) { dispatch("hl.dsp.exec_cmd(" + q(cmd) + ")") }
    function focusWindow(c) {
        if (!c) return
        if (isMinimized(c)) { unminimize(c); return }
        if (c.workspace.name.startsWith("special:orchard-"))
            dispatch("hl.dsp.window.move({ workspace = " + q(focusedWorkspace) + ", window = " + sel(c.address) + " })")
        dispatch("hl.dsp.focus({ window = " + sel(c.address) + " })")
        dispatch("hl.dsp.window.bring_to_top()")   // 0.57: no arguments, acts on the focused window
        refocus.address = c.address; refocus.restart()
    }
    // a menu, the Dock or Mission Control may still have the keyboard: letting go of it, Hyprland hands the focus
    // back to the window that had it before. So it is asked for once more when that is over
    Timer {
        id: refocus
        property string address: ""
        interval: 60
        onTriggered: {
            if (!root.clients.some(c => c.address === address && !root.isMinimized(c))) return
            root.dispatch("hl.dsp.focus({ window = " + root.sel(address) + " })")
            root.dispatch("hl.dsp.window.bring_to_top()")
        }
    }
    // A window in the Dock or of a hidden app is wanted: back with it, as if it had been clicked there.
    function summon(address) { withFresh({ address: address }, c => unpark(c)) }
    function unpark(c) {
        if (!c.workspace || !isMinimized(c) && !isHidden(c)) return
        if (isHidden(c)) for (const w of windowsOf(c["class"])) if (isHidden(w) && w.address !== c.address)
            dispatch("hl.dsp.window.move({ workspace = " + q(focusedWorkspace) + ", window = " + sel(w.address) + ", follow = false })")
        focusWindow(c)
    }
    // Those workspaces are never to be seen. Something focused a window there all the same and Hyprland
    // opened it: the window looks open but is still parked. Close it again and bring the window back.
    property string special: ""
    function specialShown(name) {
        special = name
        if (name !== minimizedWs && name !== hiddenWs) return
        withFresh({ address: "" }, () => {
            if (special !== name) return
            const c = clients.filter(w => w.workspace.name === name).sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0]
            dispatch("hl.dsp.workspace.toggle_special(" + q(name.slice(8)) + ")")
            if (c) unpark(c)
        })
    }
    // Clicking an app in the Dock / switcher: unhide its windows, then bring the newest forward.
    function activateApp(cls) {
        const wins = windowsOf(cls)
        if (!wins.length) return false
        for (const w of wins) if (isHidden(w)) dispatch("hl.dsp.window.move({ workspace = " + q(focusedWorkspace) + ", window = " + sel(w.address) + " })")
        const shown = wins.filter(w => !isMinimized(w)).sort((a, b) => a.focusHistoryID - b.focusHistoryID)
        focusWindow(shown.length ? shown[0] : wins[0])
        return true
    }
    function closeWindow(c) { if (c) dispatch("hl.dsp.window.close({ window = " + sel(c.address) + " })") }
    function closeActive() { dispatch("hl.dsp.window.close()") }
    function quitApp(cls) { for (const w of windowsOf(cls)) closeWindow(w) }
    // the shell's own windows (System Settings) are this process: killing it would take the desktop with it
    function forceQuit(c) {
        if (c && c.pid === Quickshell.processId) { closeWindow(c); return }
        if (c && c.pid > 0) Quickshell.execDetached(["kill", "-9", String(c.pid)])
    }
    // The client list is refreshed on events, and Hyprland sends none when a window is moved or
    // resized: ask for the current geometry before animating from it.
    property var freshWaiters: []
    function withFresh(c, fn) {
        freshWaiters.push(list => fn((list && list.find(w => w.address === c.address)) || c))
        if (!freshProc.running) freshProc.running = true
    }
    function flushFresh(list) {
        const ws = freshWaiters
        freshWaiters = []
        for (const w of ws) w(list)
    }
    Process {
        id: freshProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = null
                try { list = JSON.parse(text) } catch (e) {}
                if (list) root.clients = list.filter(c => c.mapped && c["class"] !== "" && !c.title.startsWith("orchard-"))
                root.flushFresh(list)
            }
        }
        onExited: if (root.freshWaiters.length) root.flushFresh(null)
    }
    function minimize(c) {
        c = c || activeClient
        if (!c) return
        if (Genie.available) {                              // the plugin knows the window itself
            c = clients.find(w => w.address === c.address) || c
            if (c.workspace && (!isMinimized(c) || Genie.restoring(c.address))) { minimizeNow(c); return }
            if (c.workspace) return
        }
        withFresh(c, fresh => minimizeNow(fresh))
    }
    function minimizeNow(c) {
        // remember its Space and screen: restoring puts it back there, like macOS
        if (c.workspace && !String(c.workspace.name).startsWith("special:"))
            minFrom[c.address] = { workspace: c.workspace.name, monitor: c.monitor }
        // on a Space you aren't looking at: there is nothing to see leave
        const mon = Hyprland.monitors.values.find(m => m.id === c.monitor)
        if (c.workspace && !isMinimized(c) && mon && mon.activeWorkspace && mon.activeWorkspace.name !== c.workspace.name) { moveNow(c, false); return }
        if (Genie.start(c, false, "")) return
        const go = () => moveNow(c, false)
        if (!Shell.animateMinimize(c, false, go)) go()
    }
    function hideApp(cls) {
        cls = cls || activeClass
        for (const w of windowsOf(cls)) if (!isMinimized(w))
            dispatch("hl.dsp.window.move({ workspace = " + q(hiddenWs) + ", window = " + sel(w.address) + ", follow = false })")
    }
    function hideOthers(cls) {
        cls = cls || activeClass
        for (const c of runningClasses) if (c !== cls) hideApp(c)
    }
    function showAll() {
        for (const w of clients) if (isHidden(w))
            dispatch("hl.dsp.window.move({ workspace = " + q(focusedWorkspace) + ", window = " + sel(w.address) + ", follow = false })")
    }
    property var minFrom: ({})          // address → { workspace, monitor } it was minimised from
    function unminimize(c) {
        if (!c) return
        if (Genie.available) unminimizeNow(c)
        else withFresh(c, fresh => unminimizeNow(fresh))
    }
    function unminimizeNow(c) {
        const from = minFrom[c.address]
        const ws = from ? from.workspace : String(focusedWorkspace)
        // a window that goes back to another Space slides in with it
        const mon = from ? Hyprland.monitors.values.find(m => m.id === from.monitor) : null
        const here = !from || !!mon && !!mon.activeWorkspace && mon.activeWorkspace.name === ws
        if (here && Genie.start(c, true, ws)) return
        const back = () => moveNow(c, true)
        if (!Shell.animateMinimize(c, true, back)) back()
    }
    // without any animation of ours
    function moveNow(c, restore) {
        if (!restore) {
            dispatch("hl.dsp.window.move({ workspace = " + q(minimizedWs) + ", window = " + sel(c.address) + ", follow = false })")
            return
        }
        const from = minFrom[c.address]
        delete minFrom[c.address]
        dispatch("hl.dsp.window.move({ workspace = " + q(from ? from.workspace : focusedWorkspace) + ", window = " + sel(c.address) + " })")
        dispatch("hl.dsp.focus({ window = " + sel(c.address) + " })")
        dispatch("hl.dsp.window.bring_to_top()")
    }
    function toggleZoom(c) {
        c = c || activeClient
        if (c) dispatch("hl.dsp.window.fullscreen({ mode = \"maximized\", window = " + sel(c.address) + " })")
    }
    function toggleFullscreen(c) {
        c = c || activeClient
        if (c) dispatch("hl.dsp.window.fullscreen({ window = " + sel(c.address) + " })")
    }
    function center(c) {
        c = c || activeClient
        if (c) dispatch("hl.dsp.window.center({ window = " + sel(c.address) + " })")
    }
    // Window ▸ Move & Resize: fractions of the usable area of the window's monitor.
    function place(x, y, w, h, c) {
        c = c || activeClient
        if (!c) return
        Quickshell.execDetached([Quickshell.shellDir + "/../bin/orchard", "place", c.address, String(x), String(y), String(w), String(h)])
    }
    // Send a keyboard shortcut to the frontmost window (menu items like Copy, New Tab, Find…).
    function shortcut(mods, key, c) {
        c = c || activeClient
        let s = "hl.dsp.send_shortcut({ mods = " + q(mods) + ", key = " + q(key)
        if (c) s += ", window = " + sel(c.address)
        dispatch(s + " })")
    }
    function workspace(id) { dispatch("hl.dsp.focus({ workspace = " + q(id) + " })") }
    function moveToWorkspace(c, id) {
        if (c) dispatch("hl.dsp.window.move({ workspace = " + q(id) + ", window = " + sel(c.address) + ", follow = false })")
    }
}
