pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.motion

// Three (or four) fingers up and down: Mission Control and App Exposé are stuck to the hand. Stop
// half-way and they stop half-way; let go and they fly on with the hand's speed. hypr/orchard.lua
// sends every movement as an event:  custom>>mission,begin,up|down · mission,move,DY,MS · mission,end,MS,CANCELLED
Singleton {
    id: root
    property bool held: false
    property real pull: 0                // how far open the fingers have it; past 1 is pulling too far
    signal grabbed()                     // whatever flies, stand still: the hand has it
    signal letGo(real speed)             // … go on alone; Shell.missionOpen says where to

    property int sign: -1                // the way that opens: -1 up (Mission Control), 1 down (App Exposé)
    property bool wasOpen: false
    property real speed: 0               // of `pull`, per second
    property real last: 0                // the trackpad's clock, ms: the events may arrive in clumps
    property real fresh: 0
    readonly property var spec: Motion.spec("mission.finger")

    function begin(dir) {
        const shown = Shell.missionShown
        wasOpen = Shell.missionOpen
        if (!wasOpen && shown <= 0) {
            const app = dir === "down" ? Wm.activeClass : ""
            if (dir === "down" && !app) return
            Shell.closeAll()
            Shell.exposeApp = app
        } else if (!wasOpen) Shell.exposeApp = Shell.missionApp      // caught on its way out
        sign = Shell.exposeApp ? 1 : -1
        pull = Math.min(1, shown)
        speed = 0; last = 0; fresh = 0
        held = true
        grabbed()
        Shell.missionOpen = true
    }
    function move(dy, ms) {
        if (!held) return
        const d = sign * dy / (spec.distance || 300)
        const dt = (ms - last) / 1000
        if (!last) last = ms
        else {
            fresh += d
            if (dt >= 0.004) {
                speed += (fresh / dt - speed) * (1 - Math.exp(-dt / 0.04))
                fresh = 0; last = ms
            }
        }
        // held at the ends, so turning around is felt at once
        pull = Math.max(0, Math.min(1.5, pull + d))
    }
    function end(ms, cancelled) {
        if (!held) return
        const v = cancelled || ms - last > 80 ? 0 : Math.max(-8, Math.min(8, speed))
        const far = spec.far || 0.35
        // a flick decides by itself; a slow hand has to have come part of the way
        const open = cancelled ? wasOpen : Math.abs(v) > (spec.flick || 1) ? v > 0 : pull > (wasOpen ? 1 - far : far)
        held = false
        Shell.missionOpen = open
        letGo(v)
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            // the end of a swipe is lost when the config is loaded again in the middle of it
            if (ev.name === "configreloaded") root.end(0, true)
            if (ev.name !== "custom") return
            const a = String(ev.data).split(",")
            if (a[0] !== "mission") return
            if (a[1] === "begin") root.begin(a[2])
            else if (a[1] === "move") root.move(Number(a[2]), Number(a[3]))
            else if (a[1] === "end") root.end(Number(a[2]), a[3] === "true")
        }
    }
    // closed some other way meanwhile (Esc, a click)
    Connections {
        target: Shell
        function onMissionOpenChanged() { if (!Shell.missionOpen && root.held) { root.held = false; root.letGo(0) } }
    }
}
