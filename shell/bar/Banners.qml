pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Notification banners: slide in at the top right, stay 5 s (critical ones until handled).
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    readonly property bool primary: Shell.mainScreen === modelData
    visible: primary && cards.count > 0 && !Shell.missionOpen && !(Shell.popup === "nc")
    anchors { top: true; right: true }
    margins.top: 0
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 380
    implicitHeight: 600
    color: "transparent"
    WlrLayershell.namespace: "orchard-banner"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region { item: list }

    // Patched in place: a new banner pushes the others down, one that goes slides out first and the
    // rest close up. (A plain list as the model rebuilt every card, so all of them slid in again.)
    ListModel { id: cards }
    function sync() {
        const want = Notifs.banners
        for (let i = 0; i < cards.count; i++) {
            const gone = !want.includes(cards.get(i).nid)
            if (cards.get(i).leaving !== gone) cards.setProperty(i, "leaving", gone)
        }
        // newest first
        for (let k = want.length - 1; k >= 0; k--) {
            let at = -1
            for (let i = 0; i < cards.count; i++) if (cards.get(i).nid === want[k]) at = i
            if (at < 0) cards.insert(0, { nid: want[k], leaving: false })
        }
        // the window is hidden (Notification Center, Mission Control): nobody sees them leave
        if (!win.visible) for (let i = cards.count - 1; i >= 0; i--) if (cards.get(i).leaving) cards.remove(i)
        place()
    }
    function gone(nid) {
        for (let i = 0; i < cards.count; i++) if (cards.get(i).nid === nid && cards.get(i).leaving) { cards.remove(i); break }
        place()
    }
    property real listHeight: 0
    function place() {
        let y = 0
        for (let i = 0; i < rep.count; i++) {
            const c = rep.itemAt(i)
            if (!c) continue
            if (!c.leaving) { c.restY = y; y += c.height + 8 }
        }
        listHeight = y
    }
    Component.onCompleted: { sync(); Shell.probed["banners"] = win }
    function probeState() { const o = []; for (let i = 0; i < rep.count; i++) { const c = rep.itemAt(i); if (c) o.push(c.nid, c.x, c.y) } return o }
    Connections { target: Notifs; function onBannersChanged() { win.sync() } }

    Item {
        id: list
        x: 12; y: Theme.barHeight + 8
        width: 356; height: win.listHeight
        Repeater {
            id: rep
            model: cards
            NotificationCard {
                id: card
                required property int nid
                required property bool leaving
                property real restY: 0
                property bool born: false
                width: 356
                banner: true
                // the notification is forgotten as soon as it is dismissed; the card still has to leave
                property var kept: null
                readonly property var live: Notifs.get(nid)
                onLiveChanged: if (live) kept = live
                item: live ?? kept
                onHeightChanged: win.place()
                Component.onCompleted: { if (live) kept = live; win.place(); ySpring.jump(restY); born = true }
                Timer {
                    // not while someone is reading it or reaching for a button; 0 = its app wants it to stay
                    readonly property real asked: card.live && card.live.n ? card.live.n.expireTimeout : -1
                    running: !card.leaving && !card.hovered && !!card.live && card.live.urgency !== NotificationUrgency.Critical && asked !== 0
                    interval: asked > 0 ? Math.max(3000, asked) : card.choices.length ? 10000 : 5000
                    onTriggered: Notifs.hideBanner(card.nid)
                }
                x: xSpring.value
                y: ySpring.value
                Spring {
                    id: xSpring
                    initial: 380
                    target: card.leaving ? 390 : 0
                    spec: Motion.spec("banner.slide"); epsilon: 0.3
                    onSettled: if (card.leaving) win.gone(card.nid)
                }
                Spring { id: ySpring; target: card.restY; animate: card.born; spec: Motion.spec("banner.stack"); epsilon: 0.3 }
            }
        }
    }
}
