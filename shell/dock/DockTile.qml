pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.config
import qs.motion
import qs.services
import qs.widgets

// One Dock icon: magnification, hover label, running dot, launch bounce, click / right-click,
// press-and-drag (the Dock does the reordering), Bin pop, minimised-window thumbnail.
Item {
    id: tile
    property var item
    property string key                  // stable model key (pinned id / running class / window address)
    property string iconSource
    property string thumbSource          // minimised window: still frame of the window (app icon becomes a badge)
    property string label
    property bool running: false
    property bool minimizedWindow: false
    property int baseSize: 52
    property bool magnify: false
    property real maxScale: 1.6
    property real mouseX: -1000          // pointer, in the un-magnified row's coordinates
    property real slotTarget: 0          // this tile's centre in the un-magnified row, once the row is at rest
    readonly property real slot: slotSpring.value
    property bool leaving: false         // no longer in the Dock: closes its gap, then says `gone`
    signal gone()
    readonly property real probeLift: bounce.lift
    property real rowLeft: 0             // where the un-magnified row starts, in window coordinates
    property real amount: 0              // 0..1: magnification eases in/out as the pointer enters/leaves
    // drag-to-reorder (driven by the Dock)
    property bool draggable: false
    property bool held: false            // some tile is being dragged: width changes animate
    property bool ghosted: false         // icon drawn elsewhere (drag ghost / minimise effect): keep the slot, hide the icon
    property bool collapsed: false       // dragged out of the Dock: the slot closes
    property real shift: 0               // slides aside to open a gap for the dragged icon
    property bool shiftAnim: true
    signal activated(var tile)
    signal context(real x, real y)
    signal dragStart(real x, real y, real dx, real dy)   // window coords; (dx, dy) = pointer − icon centre
    signal dragMove(real x, real y)
    signal dragEnd(bool cancel)

    // macOS magnification: cosine falloff over ~3 icons either side. Measured against the fixed
    // un-magnified layout (not the tile's live x), so growing icons can't move the reference
    // point and feed back into themselves.
    readonly property real dist: Math.abs(mouseX - slot)
    readonly property real reach: baseSize * 2.6
    readonly property real scaleNow: magnify && dist < reach
        ? 1 + (maxScale - 1) * amount * Math.pow(Math.cos(dist / reach * Math.PI / 2), 2) : 1
    readonly property real sz: baseSize * scaleNow

    // the gap: opens for a new tile, closes for one that leaves or is dragged out
    Spring {
        id: openSpring
        initial: 0
        target: tile.leaving || tile.collapsed ? 0 : 1
        spec: Motion.spec("dock.gap")
        epsilon: 0.002
        onSettled: if (tile.leaving) tile.gone()
    }
    Component.onCompleted: slotSpring.jump(slotTarget)     // born in place, not gliding in from slot 0
    Spring { id: slotSpring; target: tile.slotTarget; animate: tile.shiftAnim; spec: Motion.spec("dock.gap"); epsilon: 0.05 }
    Spring { id: shiftSpring; target: tile.shift; animate: tile.shiftAnim; spec: Motion.spec("dock.shift"); epsilon: 0.1 }
    readonly property real open: Math.max(0, openSpring.value)

    width: (sz + 4) * open
    height: baseSize
    transform: Translate { x: shiftSpring.value }

    // Launch bounce: until the app's window shows up (Dock stops it), 10 s at most.
    property bool bouncing: false
    property var knownWindows: []
    function bounce() {
        knownWindows = Wm.clients.map(c => c.address)
        bouncing = true
        bounceStop.restart()
    }
    // without the jump (its switch, or Reduce Motion) the icon is dimmed while the app starts
    readonly property bool still: !Settings.s.dockAnimateOpen || Motion.reduced
    function stopBounce() { bouncing = false; bounceStop.stop() }
    onRunningChanged: if (running) stopBounce()
    Timer { id: bounceStop; interval: 10000; onTriggered: tile.bouncing = false }
    // apps whose window class doesn't match their desktop id never turn this tile "running":
    // any new window while bouncing ends it
    Connections {
        target: Wm
        enabled: tile.bouncing
        function onClientsChanged() {
            if (Wm.clients.some(c => !tile.knownWindows.includes(c.address))) tile.stopBounce()
        }
    }

    // Bin: short pop when something lands in it
    function pop() { popSpring.kick(Motion.spec("dock.pop").kick || 5) }
    Spring { id: popSpring; target: 1; spec: Motion.spec("dock.pop"); epsilon: 0.002 }

    // icon centre in window coordinates + its current size (minimise / restore target)
    function iconCentre() {
        const p = iconBox.mapToItem(null, iconBox.width / 2, iconBox.height / 2)
        return { x: p.x, y: p.y, w: iconBox.width }
    }

    // pressed: darkens, eases back on release
    readonly property real dark: darkSpring.value
    Spring { id: darkSpring; target: mouse.pressed && !mouse.dragging ? 1 : 0; spec: Motion.spec("fade.quick"); epsilon: 0.005 }

    Item {
        id: iconBox
        width: tile.sz; height: tile.sz
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: bounce.lift
        // a restored window has left its tile: only the gap closes
        opacity: tile.ghosted || tile.collapsed || tile.leaving && tile.minimizedWindow ? 0 : tile.bouncing && tile.still ? 0.5 : 1
        // a minimised window lands at full size; app icons grow and shrink with their gap
        scale: popSpring.value * (tile.minimizedWindow ? 1 : Math.min(1, tile.open))
        transformOrigin: Item.Bottom
        layer.enabled: tile.dark > 0.01
        layer.effect: MultiEffect { brightness: -0.28 * tile.dark }

        Bounce {
            id: bounce
            bouncing: tile.bouncing && !tile.still
            period: Motion.spec("dock.bounce").period || 0.6
            height: tile.baseSize * (Motion.spec("dock.bounce").height || 0.5)
        }

        Image {
            id: img
            visible: !thumb.visible
            anchors.fill: parent
            source: tile.iconSource
            sourceSize: Qt.size(256, 256)
            smooth: true
            mipmap: true
            asynchronous: false
        }
        // minimised window: the window itself, scaled into the tile
        Image { id: thumbFile; visible: false; source: tile.thumbSource; smooth: true }
        ShaderEffect {
            id: thumb
            visible: tile.thumbSource !== "" && thumbFile.status === Image.Ready
            readonly property real fit: parent.width * 0.92 / Math.max(1, thumbFile.implicitWidth, thumbFile.implicitHeight)
            anchors.centerIn: parent
            width: thumbFile.implicitWidth * fit; height: thumbFile.implicitHeight * fit
            property variant source: thumbFile
            property size texSize: Qt.size(thumbFile.implicitWidth, thumbFile.implicitHeight)
            fragmentShader: Qt.resolvedUrl("../shaders/average.frag.qsb")
        }
        Rectangle {                      // hairline around the thumbnail so light windows read on light glass
            visible: thumb.visible
            anchors.centerIn: thumb
            width: thumb.width + 2; height: thumb.height + 2
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, Theme.dark ? 0.45 : 0.18)
        }
        // minimised windows carry their app's icon as a badge, like macOS
        Image {
            visible: tile.minimizedWindow
            opacity: badgeFade.value           // fades in once the window has landed
            Spring { id: badgeFade; target: tile.ghosted ? 0 : 1; spec: Motion.spec("fade.normal"); epsilon: 0.005 }
            width: parent.width * 0.38; height: width
            anchors.right: parent.right; anchors.bottom: parent.bottom
            source: tile.iconSource
            sourceSize: Qt.size(64, 64)
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: label + (minimizedWindow ? ", minimised" : running ? ", running" : "")
    Accessible.onPressAction: activated(tile)
    property bool keyed: false          // the arrows are on it (Super+F3)
    Rectangle {
        visible: tile.keyed
        anchors.fill: iconBox; anchors.margins: -3
        radius: 14; color: "transparent"
        border.width: Theme.strong ? 3 : 2; border.color: Theme.accent
    }

    // running indicator
    Rectangle {
        visible: tile.running && Settings.s.dockIndicators && !tile.collapsed
        width: 4; height: 4; radius: 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: Math.max(1, Math.round(tile.baseSize * 0.12) / 2 - 2)
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.75) : Qt.rgba(0, 0, 0, 0.65)
    }

    // hover label: fades in and out
    Item {
        opacity: labelFade.value
        visible: opacity > 0
        Spring { id: labelFade; target: (mouse.containsMouse || tile.keyed) && !mouse.pressed && !tile.held && Shell.popup !== "ctx" ? 1 : 0; spec: Motion.spec("fade.quick"); epsilon: 0.005 }
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - tile.sz - height - 12
        width: lbl.width + 22
        height: 26
        Popover { anchors.fill: parent; radius: 8; tint: Theme.menu; shadowStrength: 0.6 }
        Text {
            textFormat: Text.PlainText
            id: lbl
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 320); elide: Text.ElideMiddle
            text: tile.label
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.text
        }
    }

    MouseArea {
        id: mouse
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: Math.max(1, parent.width); height: tile.sz + 8
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property bool dragging: false
        property point pressAt
        onPressed: ev => { dragging = false; pressAt = Qt.point(ev.x, ev.y) }
        onPositionChanged: ev => {
            if (!pressed || !tile.draggable || !(ev.buttons & Qt.LeftButton)) return
            const p = mapToItem(null, ev.x, ev.y)
            if (!dragging) {
                if (Math.hypot(ev.x - pressAt.x, ev.y - pressAt.y) < 8) return
                dragging = true
                const c = iconBox.mapToItem(null, iconBox.width / 2, iconBox.height / 2)
                tile.dragStart(p.x, p.y, p.x - c.x, p.y - c.y)
            }
            tile.dragMove(p.x, p.y)
        }
        onReleased: if (dragging) tile.dragEnd(false)
        onCanceled: if (dragging) { dragging = false; tile.dragEnd(true) }
        onClicked: ev => {
            if (dragging) { dragging = false; return }
            if (ev.button === Qt.RightButton) {
                tile.openContext()
            } else tile.activated(tile)
        }
        onPressAndHold: ev => {
            if (dragging) return
            tile.openContext()
        }
    }

    // the menu hangs above the icon at its resting (un-magnified) place: magnification eases away
    // as soon as the menu opens, and the menu must not be left floating where the big icon was
    function openContext() {
        const bottom = tile.mapToItem(null, 0, tile.height).y
        tile.context(tile.rowLeft + tile.slot - 30, bottom - tile.baseSize - 16)
    }
}
