pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Minimise / restore animation (Dock ▸ Minimise windows using: Genie or Scale).
// A still frame of the window is put exactly over it, the window is swapped away underneath,
// and the frame flies into the Dock (restore: the reverse, then the window comes back).
// Click-through and only mapped while an animation runs.
// The frame grabbed on the way in is kept (Shell.minShots): it is the window's Dock tile and the
// source of the restore, because a window parked on the special workspace can't be captured.
// Also draws the Dock's drag ghost and the "poof" when an icon is dragged out of the Dock.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    readonly property var job: Shell.minFx && Shell.minFx.screen === modelData.name ? Shell.minFx : null
    readonly property var drag: Shell.dockDrag && Shell.dockDrag.screen === modelData.name ? Shell.dockDrag : null
    visible: job !== null || drag !== null
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "orchard-fx"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property real p: 0                     // 0 = window where it is, 1 = in the Dock
    property bool started: false
    readonly property bool genie: Settings.s.dockMinimizeEffect !== "scale" && !Settings.s.reduceMotion

    onJobChanged: {
        started = false
        if (!job) { Shell.minTileShown = false; return }
        Shell.minTileShown = job.restore
        targetX = job.tx; targetY = job.ty; targetW = job.tw
        p = job.restore ? 1 : 0
        giveUp.restart()
        if (cacheUrl && cached.status === Image.Ready) settle.restart()
    }
    // Where the picture lands. The Dock re-centres its row while the window is on its way, so the
    // second half of the flight steers onto the tile's real place.
    property real targetX: 0
    property real targetY: 0
    property real targetW: 48
    // the still as the tile shows it: fitted into the icon square less the tile's 4 % margins
    readonly property real fit: 0.92 * targetW / Math.max(1, shot.width, shot.height)
    onPChanged: {
        if (!job || job.restore || !started || p < 0.35) return
        const d = Shell.docks[modelData.name]
        const t = d && d.liveTarget ? d.liveTarget(job.address) : null
        if (!t) return
        const s = Math.min(1, (p - 0.35) / 0.4), k = s * s * (3 - 2 * s)
        targetX = job.tx + (t.x - job.tx) * k
        targetY = job.ty + (t.y - job.ty) * k
        targetW = job.tw + (t.w - job.tw) * k
    }
    function begin() {
        if (!job || started) return
        // `frame` is never drawn before this point (nothing visible uses it), so it has never
        // grabbed while live; once `started` turns it non-live it only grabs on request. Without
        // this, only the first animation after the shell starts had a picture, all later ones
        // drew an empty texture and the window just faded away.
        frame.scheduleUpdate()
        started = true
        giveUp.stop()
        if (job.restore) tileAway.restart()
        if (!job.restore) {
            // keep a still of the window (Dock tile + restore), then take the real window away;
            // the frozen frame covers it, so swapping a frame later is invisible
            const j = job
            let swapped = false
            const swap = () => { if (!swapped) { swapped = true; j.swap() } }
            const s = Math.min(1, 1600 / Math.max(1, shot.width))
            const ok = shot.grabToImage(res => { Shell.setMinShot(j.address, res); swap() },
                                        Qt.size(Math.round(shot.width * s), Math.round(shot.height * s)))
            if (ok) { swapLate.fn = swap; swapLate.restart() }
            else swap()
        }
        anim.from = p; anim.to = job.restore ? 0 : 1
        anim.restart()
    }
    function finish() {
        const j = job
        if (!j) return
        if (j.restore) { j.swap(); doneLater.restart() }   // window back first, then drop the frame once it has faded in
        else { Shell.minTileShown = true; landed.restart() }   // tile first, picture two frames later
    }
    Timer { id: landed; interval: 40; onTriggered: { Shell.minFx = null; Shell.minTileShown = false } }
    Timer { id: tileAway; interval: 34; onTriggered: Shell.minTileShown = false }
    // grab never called back: minimise anyway
    Timer { id: swapLate; interval: 150; property var fn: null; onTriggered: if (fn) { fn(); fn = null } }
    // no frame within 250 ms (capture unsupported, window gone): just do it without the show
    Timer { id: giveUp; interval: 450; onTriggered: { if (win.job) { win.job.swap(); Shell.minFx = null } } }
    Timer {
        id: doneLater; interval: 280      // covers Hyprland fading the window back in
        onTriggered: { const j = win.job; Shell.minFx = null; if (j) Shell.dropMinShot(j.address) }
    }
    Timer { id: settle; interval: 50; onTriggered: win.begin() }   // let a frame reach the texture
    NumberAnimation {
        id: anim; target: win; property: "p"
        duration: win.genie ? 500 : 300
        easing.type: win.genie ? Easing.Linear : Easing.InOutQuad   // the genie shader eases each phase itself
        onFinished: win.finish()
    }

    readonly property var toplevel: job ? (Hyprland.toplevels.values.find(t => ("0x" + t.address) === job.address || t.address === job.address) ?? null) : null

    // restore: the still kept from the minimise
    readonly property string cacheUrl: job && job.restore ? Shell.minShot(job.address) : ""
    Image {
        id: cached
        x: shot.x; y: shot.y; width: shot.width; height: shot.height
        source: win.cacheUrl
        asynchronous: false
        smooth: true
        onStatusChanged: if (status === Image.Ready && win.cacheUrl) settle.restart()
    }
    ScreencopyView {
        id: shot
        x: win.job ? win.job.x : 0
        y: win.job ? win.job.y : 0
        width: win.job ? win.job.w : 1
        height: win.job ? win.job.h : 1
        captureSource: win.toplevel && !win.cacheUrl ? win.toplevel.wayland : null
        live: true                          // one-shot captures fail on 0.57; stream, then freeze
        onHasContentChanged: if (hasContent) settle.restart()
    }
    ShaderEffectSource {                    // the frame as a texture; hides the plain copy
        id: frame
        sourceItem: win.cacheUrl ? cached : shot
        hideSource: true
        // frozen from the moment the animation starts (begin() asks for that one grab), so the
        // window can be swapped away underneath; the restore still is static anyway
        live: !win.started || !!win.cacheUrl
        smooth: true; mipmap: true          // no shimmer while it shrinks to icon size
        visible: false
    }

    // genie
    ShaderEffect {
        visible: win.started && win.genie
        x: shot.x; y: shot.y; width: shot.width; height: shot.height
        property variant source: frame
        property real progress: win.p
        property real tx: win.targetX - x
        property real ty: win.targetY - y
        property real tw: width * win.fit
        property real th: height * win.fit
        property real ww: width
        property real wh: height
        property real radius: 12
        mesh: GridMesh { resolution: Qt.size(8, 160) }
        vertexShader: Qt.resolvedUrl("../shaders/genie.vert.qsb")
        fragmentShader: Qt.resolvedUrl("../shaders/genie.frag.qsb")
    }

    // scale: a ShaderEffect (default shaders) draws the texture; a ShaderEffectSource of the
    // hidden `frame` would draw nothing
    ShaderEffect {
        visible: win.started && !win.genie
        property variant source: frame
        readonly property real tw: shot.width * win.fit
        readonly property real th: shot.height * win.fit
        x: win.job ? shot.x + (win.targetX - tw / 2 - shot.x) * win.p : 0
        y: win.job ? shot.y + (win.targetY - th / 2 - shot.y) * win.p : 0
        width: shot.width + (tw - shot.width) * win.p
        height: shot.height + (th - shot.height) * win.p
    }

    // ---- Dock drag ghost / poof ---------------------------------------------------------------
    onDragChanged: {
        if (!drag) return
        if (drag.mode === "settle") {
            // lands with the speed of the hand
            ghostX.target = drag.x; ghostY.target = drag.y
            ghostX.from(ghostX.value, ghost.vx); ghostY.from(ghostY.value, ghost.vy)
            if (!ghostX.running && !ghostY.running) Shell.dockGhostLanded()
        } else if (drag.mode === "drag") {
            ghost.track(drag.x, drag.y)
            ghost.t = 0
        } else if (drag.mode === "poof" || drag.mode === "fade") {
            ghostX.jump(drag.x); ghostY.jump(drag.y)
            goneAnim.duration = 1000 * Motion.spec(drag.mode === "poof" ? "dock.poof" : "dock.fadeOut").duration
            goneAnim.restart()
        }
    }
    Item {
        id: ghost
        visible: win.drag !== null
        readonly property real cx: ghostX.value
        readonly property real cy: ghostY.value
        property real vx: 0                  // the hand's speed, px/s, smoothed over ~40 ms
        property real vy: 0
        property real lastMove: 0
        function track(x, y) {
            const now = Date.now(), dt = (now - lastMove) / 1000
            if (dt > 0.1) { vx = 0; vy = 0 }
            else if (dt > 0) {
                const k = 1 - Math.exp(-dt / 0.04)
                vx += ((x - ghostX.value) / dt - vx) * k
                vy += ((y - ghostY.value) / dt - vy) * k
            }
            if (dt > 0) lastMove = now
            ghostX.jump(x); ghostY.jump(y)
        }
        function landed() {
            if (win.drag && win.drag.mode === "settle" && !ghostX.running && !ghostY.running) Shell.dockGhostLanded()
        }
        Spring { id: ghostX; spec: Motion.spec("dock.drop"); epsilon: 0.3; onSettled: ghost.landed() }
        Spring { id: ghostY; spec: Motion.spec("dock.drop"); epsilon: 0.3; onSettled: ghost.landed() }
        property real t: 0                   // poof / fade progress
        readonly property real size: win.drag ? win.drag.size : 48
        readonly property bool poof: !!win.drag && win.drag.mode === "poof"
        NumberAnimation {
            id: goneAnim; target: ghost; property: "t"; from: 0; to: 1
            easing.type: Easing.OutCubic
            onFinished: {
                const d = win.drag
                if (d && (d.mode === "poof" || d.mode === "fade")) Shell.dockDrag = null
            }
        }

        Image {
            x: ghost.cx - width / 2; y: ghost.cy - height / 2
            width: ghost.size; height: ghost.size
            source: win.drag ? win.drag.icon : ""
            sourceSize: Qt.size(256, 256)
            smooth: true; mipmap: true
            // poof: the icon is gone in the first third, the cloud takes over
            opacity: ghost.poof ? Math.max(0, 1 - ghost.t * 3) : 1 - ghost.t
            scale: ghost.poof ? 1 - Math.min(1, ghost.t * 3) * 0.6 : 1
        }
        // "Remove" hint while the icon is far enough out of the Dock
        Item {
            opacity: removeFade.value
            visible: opacity > 0
            Spring { id: removeFade; target: win.drag && win.drag.out && win.drag.mode === "drag" ? 1 : 0; spec: Motion.spec("fade.quick"); epsilon: 0.005 }
            x: ghost.cx - width / 2
            y: ghost.cy - ghost.size / 2 - height - 10
            width: rmLbl.implicitWidth + 22; height: 26
            Popover { anchors.fill: parent; radius: 8; tint: Theme.menu; shadowStrength: 0.6 }
            Text {
                id: rmLbl
                anchors.centerIn: parent
                text: "Remove"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.text
            }
        }
        // the poof cloud: a ring of puffs that swell, drift out and fade
        Repeater {
            model: 8
            Rectangle {
                required property int index
                readonly property real ang: index * Math.PI * 2 / 7 + 0.4
                readonly property bool centre: index === 7
                readonly property real r0: ghost.size * (centre ? 0.42 : 0.3)
                readonly property real d: centre ? 0 : ghost.size * (0.22 + 0.42 * ghost.t)
                visible: ghost.poof
                width: r0 * 2 * (0.55 + 1.0 * ghost.t); height: width; radius: width / 2
                x: ghost.cx + Math.cos(ang) * d - width / 2
                y: ghost.cy + Math.sin(ang) * d - width / 2 - ghost.size * 0.1 * ghost.t
                opacity: ghost.t < 0.15 ? ghost.t / 0.15 : Math.pow(1 - (ghost.t - 0.15) / 0.85, 1.4)
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.08)
                gradient: Gradient {
                    GradientStop { position: 0; color: "#ffffff" }
                    GradientStop { position: 1; color: "#dcdde2" }
                }
            }
        }
    }

    // read by motion/Probe.qml
    Component.onCompleted: Shell.probed["fx"] = win
    function probeState() { return [p, ghostX.value, ghostY.value] }
}
