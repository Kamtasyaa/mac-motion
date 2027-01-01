pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Mission Control (Super+Tab / F3 / three fingers up): every window of the current Space spread out
// as live previews, the Spaces bar on top (click to switch, + to add, drop a window on a
// Space to move it). App Exposé (three fingers down) shows one app's windows.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    readonly property var mon: Hyprland.monitorFor(modelData)
    readonly property bool want: Shell.missionOpen
    readonly property bool live: want || tSpring.running || t > 0
    // never taken down: making the surface anew took 150 ms, and the hand was well on its way by then.
    // Unused it waits behind the windows, next to the wallpaper: nothing to click, nothing drawn
    mask: Region { width: win.live ? win.width : 0; height: win.live ? win.height : 0 }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "orchard-mission"
    WlrLayershell.layer: live ? WlrLayer.Overlay : WlrLayer.Background
    WlrLayershell.keyboardFocus: want && Shell.mainScreen === modelData ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int wsId: mon && mon.activeWorkspace ? mon.activeWorkspace.id : 1
    readonly property var wins: Wm.clients.filter(c =>
        app ? c["class"] === app && !Wm.isMinimized(c)
                        : c.workspace.id === wsId && c.monitor === (mon ? mon.id : 0))
    readonly property var spaces: {
        const ids = Wm.workspaces.filter(w => !mon || w.monitorID === mon.id).map(w => w.id)
        if (!ids.includes(wsId)) ids.push(wsId)
        return ids.sort((a, b) => a - b)
    }

    // 0 = windows where they are, 1 = spread out. One spring both ways: closing half-way through
    // opening turns it around from where it is.
    // Past 1 it gives less and less: a hard flick used to shrink the windows by a fifth too much and back.
    readonly property real t: tSpring.value <= 1 ? Math.max(0, tSpring.value) : 1 + 0.05 * (1 - Math.exp(-(tSpring.value - 1) / 0.05))
    Spring { id: tSpring; target: win.want && win.primed ? 1 : 0; spec: Motion.spec("mission.open"); onSettled: if (!win.want) win.finish()
        // the windows are home: whatever speed is left has nowhere to go
        onValueChanged: if (!win.want && !held && running && value <= 0) jump(0) }
    // fingers on the trackpad (services/Hand.qml): they set the value, the spring takes over when they lift.
    // `late` is what they had moved before the pictures were there, made up for in a moment
    Spring { id: late; spec: ({ response: 0.16, damping: 1 }); onValueChanged: win.follow() }
    property real flung: 0               // let go before the pictures were there: the speed to start with
    function follow() {
        if (!Hand.held || !primed) return
        const p = Hand.pull + late.value
        tSpring.value = p <= 1 ? Math.max(0, p) : 1 + 0.05 * (1 - Math.exp(-3 * (p - 1)))
    }
    onPrimedChanged: {
        if (!primed) return
        if (Hand.held) { late.from(-Hand.pull); follow() }
        else if (flung > 0) tSpring.kick(flung)
        flung = 0
    }
    Connections {
        target: Hand
        function onGrabbed() { late.jump(0); win.flung = 0; tSpring.hold() }
        function onPullChanged() { win.follow() }
        function onLetGo(speed) {
            late.jump(0)
            if (win.want && !win.primed) { win.flung = speed; speed = 0 }
            // pulled all the way back: already there. With the hand's speed it set off again, below 0, and the
            // pictures (gone by then) came back empty: the app's icon flashed over the window
            if (!win.want && tSpring.value <= 0) speed = 0
            tSpring.release(speed)
            if (!win.want && !tSpring.running) win.finish()
        }
    }
    onTChanged: {
        if (want && t > 0.9) settledIn = true
        if (Shell.mainScreen === modelData) Shell.missionShown = t
    }
    onAppChanged: if (Shell.mainScreen === modelData) Shell.missionApp = app
    // held still just after the start, the real windows must not show through next to their pictures
    Spring { id: cover; target: Hand.held && win.want && win.primed ? 1 : 0; spec: Motion.spec("fade.quick") }
    // the windows have mostly arrived: now there is time for the small pictures in the Spaces bar
    property bool settledIn: false
    onLiveChanged: if (!live) settledIn = false
    property string app: ""              // App Exposé's app, kept until the windows are back
    property var then: null
    // the first pictures of the windows arrive a frame or two after opening. Until then the real
    // windows are still what you see, so nothing moves before the copies are there, and where the
    // windows are now is known (6 frames at most)
    property bool primed: false
    property int listedBefore: 0
    FrameAnimation {
        property int n: 0
        running: win.want && !win.primed
        onRunningChanged: n = 0
        onTriggered: if (++n > 6 || n > 1 && Wm.listed !== win.listedBefore && Array.from(stage.children).every(c => c.captured !== false)) win.primed = true
    }
    onWantChanged: if (want) { if (t === 0) { primed = false; listedBefore = Wm.listed; Wm.refreshNow() } then = null; pick = ""; app = Shell.exposeApp; keys.forceActiveFocus() }
    function close(fn) { then = fn || null; Shell.missionOpen = false }
    function finish() { const f = then; then = null; app = ""; Shell.exposeApp = ""; if (f) f() }

    // the desktop without its windows: they are all in here, as live pictures. It comes in quickly
    // so shadows and title bars (not part of those pictures) dissolve instead of blinking off
    Image {
        anchors.fill: parent
        source: Theme.wallpaperUrl
        sourceSize: Qt.size(win.width * 2, win.height * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        // never quite 0: the picture is handed to the GPU before anything moves, not on the first moving frame
        opacity: Math.max(0.004, Math.min(1, win.t * 5), cover.value)
    }
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.05, 0.06, 0.1, 0.38 * win.t)
    }
    MouseArea { anchors.fill: parent; onClicked: win.close(null) }
    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const d = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[ev.key]
            ev.accepted = true
            if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_Up && (ev.modifiers & Qt.ControlModifier)) win.close(null)
            else if (d) win.step(d[0], d[1])
            else if (ev.key === Qt.Key_Tab) win.walk(1)
            else if (ev.key === Qt.Key_Backtab) win.walk(-1)
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) win.go()
            else ev.accepted = false
        }
    }
    // what the arrows are on: a window's address, "space:ID" in the bar on top, or "+"
    property string pick: ""
    function tiles() { return Array.from(stage.children).filter(c => c.homeX !== undefined).sort((a, b) => a.index - b.index) }
    function walk(d) {
        const all = tiles().map(c => c.modelData.address).concat(app ? [] : spaces.map(s => "space:" + s), app ? [] : ["+"])
        if (all.length) pick = all[(all.indexOf(pick) + d + all.length + (pick === "" && d < 0 ? 1 : 0)) % all.length]
    }
    function step(dx, dy) {
        const l = tiles(), bar = app ? [] : spaces.map(s => "space:" + s).concat("+"), at = bar.indexOf(pick)
        if (at >= 0) {
            if (dx) pick = bar[Math.max(0, Math.min(bar.length - 1, at + dx))]
            else if (dy > 0 && l.length) pick = l[0].modelData.address
            return
        }
        const from = l.find(c => c.modelData.address === pick)
        if (!from) { pick = l.length ? l[0].modelData.address : bar[spaces.indexOf(wsId)] ?? ""; return }
        let best = null, bestD = Infinity
        for (const c of l) {
            const x = c.gx + c.sw / 2 - from.gx - from.sw / 2, y = c.gy + c.sh / 2 - from.gy - from.sh / 2
            const along = dx ? x * dx : y * dy, off = Math.abs(dx ? y : x)
            if (c === from || along < 2 || dx && c.row !== from.row || dy && c.row === from.row) continue
            if (along + 2 * off < bestD) { bestD = along + 2 * off; best = c }
        }
        if (best) pick = best.modelData.address
        else if (dy < 0 && bar.length) pick = bar[Math.max(0, spaces.indexOf(wsId))]
    }
    function go() {
        if (pick === "+") { addSpace(); return }
        if (pick.startsWith("space:")) { const id = Number(pick.slice(6)); close(() => Wm.workspace(id)); return }
        const c = tiles().find(c => c.modelData.address === pick)
        close(null)
        if (c) Wm.focusWindow(c.client)
    }
    function addSpace() {
        const next = Math.max(...spaces) + 1
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(String(next)) + " })")
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(String(wsId)) + " })")
        Wm.refresh()
    }

    // ---- Spaces bar ---------------------------------------------------------------------
    Row {
        id: spacesBar
        visible: !win.app
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14 - (1 - win.t) * 40
        opacity: win.t
        spacing: 14
        Repeater {
            model: win.spaces
            Column {
                id: sp
                required property int modelData
                spacing: 6
                readonly property bool current: modelData === win.wsId
                readonly property bool picked: win.pick === "space:" + modelData
                Accessible.role: Accessible.Button
                Accessible.name: "Desktop " + (win.spaces.indexOf(modelData) + 1) + (current ? ", current" : "")
                Accessible.onPressAction: { const id = modelData; win.close(() => Wm.workspace(id)) }
                Item {
                    id: thumb
                    width: 168; height: Math.round(168 * win.height / win.width)
                    scale: thumbM.containsMouse || sp.picked || dropArea.containsDrag ? 1.05 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                    RectangularShadow {
                        anchors.fill: parent
                        radius: 8; blur: 18; offset.y: 4
                        color: Qt.rgba(0, 0, 0, 0.35)
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 8
                        color: "black"
                        Image {
                            anchors.fill: parent
                            source: Theme.wallpaperUrl
                            sourceSize: Qt.size(336, 220)
                            fillMode: Image.PreserveAspectCrop
                        }
                        // miniature windows: one picture each, taken when the windows have mostly arrived
                        Repeater {
                            model: Wm.clients.filter(c => c.workspace.id === sp.modelData)
                            Item {
                                id: mini
                                required property var modelData
                                readonly property real sx: thumb.width / win.width
                                readonly property real bar: Wm.hasTitleBar(modelData) ? Wm.titleBarHeight * sx : 0
                                x: (modelData.at[0] - (win.mon ? win.mon.x : 0)) * sx
                                y: (modelData.at[1] - (win.mon ? win.mon.y : 0)) * sx
                                width: modelData.size[0] * sx; height: modelData.size[1] * sx
                                z: 1000 - modelData.focusHistoryID
                                Rectangle {
                                    anchors.fill: parent; anchors.topMargin: -mini.bar
                                    radius: 2
                                    color: Theme.dark ? Qt.rgba(0.2, 0.2, 0.22, 0.95) : Qt.rgba(0.97, 0.97, 0.97, 0.95)
                                    border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.3)
                                }
                                Loader {
                                    id: miniShot
                                    anchors.fill: parent
                                    active: win.settledIn
                                    sourceComponent: ScreencopyView {
                                        captureSource: (Hyprland.toplevels.values.find(t => ("0x" + t.address) === mini.modelData.address || t.address === mini.modelData.address) ?? { wayland: null }).wayland
                                        live: false
                                        layer.enabled: true
                                        layer.smooth: true
                                        layer.mipmap: true
                                        opacity: hasContent ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: Theme.medium } }
                                    }
                                }
                                Image {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, parent.height) * 0.5; height: width
                                    source: Apps.iconFor(mini.modelData["class"]); sourceSize: Qt.size(64, 64)
                                    opacity: miniShot.item && miniShot.item.hasContent ? 0 : 1
                                    Behavior on opacity { NumberAnimation { duration: Theme.medium } }
                                }
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3
                        radius: 11
                        color: "transparent"
                        border.width: 3
                        border.color: dropArea.containsDrag || sp.picked ? "white" : Theme.accent
                        opacity: sp.current || sp.picked || dropArea.containsDrag ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                    }
                    DropArea {
                        id: dropArea
                        anchors.fill: parent
                        onDropped: drop => {
                            const c = drop.source ? drop.source.client : null
                            if (c) Wm.moveToWorkspace(c, sp.modelData)
                        }
                    }
                    MouseArea {
                        id: thumbM
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: ev => {
                            if (ev.button === Qt.MiddleButton) return
                            const id = sp.modelData
                            win.close(() => Wm.workspace(id))
                        }
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Desktop " + (win.spaces.indexOf(sp.modelData) + 1)
                    font.family: Theme.font; font.pixelSize: 12; font.weight: sp.current ? Font.DemiBold : Font.Normal
                    color: "white"
                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.45)
                }
            }
        }
        // + new Space
        Rectangle {
            width: 52; height: Math.round(168 * win.height / win.width)
            radius: 8
            color: addM.containsMouse ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(1, 1, 1, 0.16)
            scale: addM.pressed ? 0.94 : addM.containsMouse ? 1.05 : 1
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
            Accessible.role: Accessible.Button
            Accessible.name: "Add Desktop"
            Accessible.onPressAction: win.addSpace()
            Tip { text: "Add Desktop" }
            Glyph { anchors.centerIn: parent; name: "plus"; size: 22; color: "white" }
            Rectangle { anchors.fill: parent; anchors.margins: -3; radius: 11; color: "transparent"; visible: win.pick === "+"; border.width: 3; border.color: "white" }
            MouseArea {
                id: addM; anchors.fill: parent; hoverEnabled: true
                onClicked: win.addSpace()
            }
        }
    }

    // ---- window spread --------------------------------------------------------------------
    Item {
        id: area
        x: 60
        y: win.app ? 60 : spacesBar.y + 168 * win.height / win.width + 60
        width: win.width - 120
        height: win.height - y - 60

        // choose the grid (rows × cols) that makes the previews largest
        readonly property var layout: {
            const n = win.wins.length
            if (!n) return { cols: 1, rows: 1, cw: width, ch: height }
            let best = null
            for (let rows = 1; rows <= n; rows++) {
                const cols = Math.ceil(n / rows)
                const cw = width / cols, ch = height / rows
                let s = Infinity
                for (const c of win.wins) s = Math.min(s, (cw - 30) / c.size[0], (ch - 50) / c.size[1])
                if (!best || s > best.s) best = { rows: rows, cols: cols, cw: cw, ch: ch, s: Math.min(s, 1) }
            }
            return best
        }

        Item {
          id: stage
          parent: win.contentItem
          anchors.fill: parent
          // until the pictures are there you still see the real windows: no shadow and no icon over them
          // (not 0: what isn't drawn isn't captured either)
          opacity: win.primed ? 1 : 0.004
          Repeater {
            // no tiles while closed: each tile streams its window (ScreencopyView live), and the
            // client list is rebuilt on every focus change, so hidden tiles re-captured every window
            // on every click (Hyprland reports each as a screencast)
            // keyed by window: a refresh of the list moves tiles, it doesn't rebuild them
            model: ScriptModel { values: win.live ? win.wins : []; objectProp: "address" }
            Item {
                id: tile
                required property var modelData
                required property int index
                readonly property bool picked: win.pick === modelData.address
                Accessible.role: Accessible.Button
                Accessible.name: (client.title || "Window") + ", " + Apps.nameFor(client["class"])
                Accessible.onPressAction: { const c = client; win.close(null); Wm.focusWindow(c) }
                readonly property var client: Wm.clients.find(c => c.address === modelData.address) ?? modelData
                readonly property var toplevel: Hyprland.toplevels.values.find(t => ("0x" + t.address) === modelData.address || t.address === modelData.address) ?? null
                readonly property int col: index % area.layout.cols
                readonly property int row: Math.floor(index / area.layout.cols)
                readonly property int inRow: Math.min(area.layout.cols, win.wins.length - row * area.layout.cols)
                readonly property real sw: modelData.size[0] * area.layout.s
                readonly property real sh: modelData.size[1] * area.layout.s
                // spread position; glides over when the grid changes under it (a window moved to another Space)
                readonly property real gx: area.x + (area.width - inRow * area.layout.cw) / 2 + col * area.layout.cw + (area.layout.cw - sw) / 2
                readonly property real gy: area.y + row * area.layout.ch + (area.layout.ch - sh) / 2
                readonly property bool glide: win.t > 0.3
                Spring { id: gxS; target: tile.gx; animate: tile.glide; spec: Motion.spec("mission.relayout"); epsilon: 0.3 }
                Spring { id: gyS; target: tile.gy; animate: tile.glide; spec: Motion.spec("mission.relayout"); epsilon: 0.3 }
                Spring { id: gsS; target: area.layout.s; animate: tile.glide; spec: Motion.spec("mission.relayout") }
                // real position on screen
                readonly property real rx: client.at[0] - (win.mon ? win.mon.x : 0)
                readonly property real ry: client.at[1] - (win.mon ? win.mon.y : 0)
                readonly property real s: 1 + (gsS.value - 1) * win.t
                readonly property real homeX: rx + (gxS.value - rx) * win.t
                readonly property real homeY: ry + (gyS.value - ry) * win.t
                x: dragging ? x : homeX + backX.value
                y: dragging ? y : homeY + backY.value
                width: client.size[0] * s
                height: client.size[1] * s
                // let go anywhere: springs back into the grid
                Spring { id: backX; spec: Motion.spec("mission.return"); epsilon: 0.3 }
                Spring { id: backY; spec: Motion.spec("mission.return"); epsilon: 0.3 }
                property bool dragging: mouse.drag.active
                readonly property bool captured: shot.hasContent
                // the title bar is Hyprland's (hyprbars), not in the window's picture: drawn here, or it would
                // blink off as the windows set out and back on as they arrive
                readonly property bool titled: Wm.hasTitleBar(client)
                readonly property real bar: titled ? Wm.titleBarHeight : 0
                onDraggingChanged: if (!dragging) { backX.from(x - homeX); backY.from(y - homeY) }
                Drag.active: dragging
                Drag.hotSpot.x: width / 2
                Drag.hotSpot.y: height / 2
                // stacked like the real windows (most recently used on top)
                z: dragging ? 2000 : 1000 - client.focusHistoryID

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -4
                    anchors.topMargin: -4 - tile.bar * tile.s
                    radius: 4 + 12 * tile.s
                    color: "transparent"
                    border.width: 4
                    border.color: Theme.accent
                    opacity: (mouse.containsMouse || tile.picked) && !tile.dragging && !Hand.held && win.t > 0.95 ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                }
                // drawn once at the window's own size and scaled as a picture, so the rounded corners and
                // the shadow are not rebuilt at a new size on every frame
                Item {
                    width: tile.client.size[0]; height: tile.client.size[1]
                    scale: tile.s
                    transformOrigin: Item.TopLeft
                    RectangularShadow {
                        anchors.fill: parent; anchors.topMargin: -tile.bar
                        radius: 12; blur: 40; offset.y: 12
                        color: Qt.rgba(0, 0, 0, 0.45)
                    }
                    Rectangle {
                        visible: tile.titled && shot.hasContent
                        y: -tile.bar; width: parent.width; height: tile.bar
                        topLeftRadius: 12; topRightRadius: 12
                        color: Wm.titleBarColor(tile.client)
                        Row {
                            x: 13; anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Repeater {
                                model: [Theme.close, Theme.minimize, Theme.zoom]
                                Rectangle {
                                    required property color modelData
                                    width: 12; height: 12; radius: 6
                                    color: tile.client.focusHistoryID === 0 ? modelData : Theme.dark ? "#4b4b4d" : "#d1d1d1"
                                }
                            }
                        }
                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 160)
                            elide: Text.ElideRight
                            text: tile.client.title
                            font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                            color: Theme.dark ? "#dcdcdc" : "#4d4d4d"
                        }
                    }
                    ScreencopyView {
                        id: shot
                        anchors.fill: parent
                        captureSource: tile.toplevel ? tile.toplevel.wayland : null
                        live: true
                        layer.enabled: true
                        layer.smooth: true
                        layer.mipmap: true
                        layer.effect: MultiEffect { maskEnabled: true; maskSource: roundMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                    }
                    Item {
                        id: roundMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        Rectangle {
                            anchors.fill: parent; radius: 12
                            topLeftRadius: tile.titled ? 0 : 12; topRightRadius: topLeftRadius
                        }
                    }
                }
                Image {
                    visible: !shot.hasContent
                    anchors.centerIn: parent
                    width: Math.min(96, parent.width * 0.4); height: width
                    source: Apps.iconFor(tile.modelData["class"]); sourceSize: Qt.size(192, 192)
                }
                // label under the window on hover (Tahoe shows app icon + title)
                Row {
                    opacity: win.t > 0.95 && (mouse.containsMouse || tile.picked || win.app !== "") && !tile.dragging ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom; anchors.topMargin: 8
                    spacing: 6
                    Image { width: 18; height: 18; source: Apps.iconFor(tile.modelData["class"]); sourceSize: Qt.size(36, 36); anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: Math.min(260, tl.implicitWidth + 14); height: 22; radius: 11
                        color: Qt.rgba(0, 0, 0, 0.45)
                        Text {
                            textFormat: Text.PlainText
                            id: tl
                            anchors.centerIn: parent
                            width: Math.min(246, implicitWidth)
                            elide: Text.ElideRight
                            text: tile.modelData.title || Apps.nameFor(tile.modelData["class"])
                            font.family: Theme.font; font.pixelSize: 12; color: "white"
                        }
                    }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    anchors.topMargin: -tile.bar * tile.s
                    hoverEnabled: true
                    drag.target: tile
                    onPositionChanged: if (!tile.picked) win.pick = ""      // the pointer moved: it points now
                    onReleased: {
                        if (tile.Drag.active) { tile.Drag.drop(); Wm.refresh() }
                    }
                    // comes to the front right away, so it is on top while the windows fly home
                    onClicked: { const c = tile.client; win.close(null); Wm.focusWindow(c) }
                }
            }
        }

          }
        Text {
            textFormat: Text.PlainText
            visible: win.wins.length === 0
            anchors.centerIn: parent
            text: win.app ? "No Windows" : ""
            font.family: Theme.fontDisplay; font.pixelSize: 22; color: Qt.rgba(1, 1, 1, 0.7)
        }
    }

    // read by motion/Probe.qml
    Component.onCompleted: Shell.probed["mission"] = win
    function probeState() { const o = [t]; for (const c of stage.children) if (c.homeX !== undefined) o.push(c.x, c.y, c.width); return o }
}
