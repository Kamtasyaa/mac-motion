pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Apps (Tahoe's Launchpad): full-screen glass, search on top, category pills, pages of
// icons with page dots; scroll / swipe / ← → between pages, type to search.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    visible: Shell.launchpadOpen && Shell.mainScreen === modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "orchard-full"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string category: "All"
    property int page: 0
    property int sel: -1
    readonly property var categories: [
        { n: "All", c: [] },
        { n: "Productivity", c: ["Office", "Development", "TextEditor", "IDE"] },
        { n: "Creativity", c: ["Graphics", "AudioVideo", "Audio", "Video", "Photography"] },
        { n: "Internet", c: ["Network", "WebBrowser", "Chat", "InstantMessaging", "Email"] },
        { n: "Games", c: ["Game"] },
        { n: "Utilities", c: ["Utility", "System", "Settings", "Accessories", "Monitor"] }
    ]
    readonly property string ql: search.text.trim().toLowerCase()
    readonly property var apps: {
        const cat = categories.find(x => x.n === category)
        return Apps.grid.filter(e => {
            if (ql) return Apps.displayName(e).toLowerCase().includes(ql) || e.name.toLowerCase().includes(ql) || (e.genericName || "").toLowerCase().includes(ql)
                        || (e.keywords || []).some(k => k.toLowerCase().includes(ql))
            if (!cat || !cat.c.length) return true
            return (e.categories || []).some(c => cat.c.includes(c))
        })
    }
    // from the screen, not the window: that has no size before it is first shown, and the whole grid
    // was built again (icons read again, a second of empty places) right when it opened
    readonly property int cols: Math.max(5, Math.min(8, Math.floor((modelData.width - 200) / 150)))
    readonly property int rows: Math.max(3, Math.min(5, Math.floor((modelData.height - 300) / 150)))
    readonly property int perPage: cols * rows
    readonly property int pages: Math.max(1, Math.ceil(apps.length / perPage))
    onSelChanged: if (sel >= 0) page = Math.floor(sel / perPage)
    onAppsChanged: { page = 0; sel = ql ? 0 : -1 }

    // Hyprland fades the layer (and its blur); the grid's zoom runs here and keeps going through
    // a close and a re-open, so changing your mind half-way never jumps.
    readonly property real t: tSpring.value
    Spring { id: tSpring; target: win.visible ? 1 : 0; spec: Motion.spec("launchpad.open") }
    readonly property real zoom: Motion.spec("launchpad.open").from || 1.06
    // every icon goes to the graphics card again when the window comes up: all pages at once held up the
    // first frame, so the pages nobody sees yet wait for the zoom to finish
    property int warm: 0
    Timer {
        interval: 50; repeat: true
        running: win.visible && win.warm < win.pages && !tSpring.running && !pageSpring.running
        onTriggered: win.warm++
    }
    // before it is first shown the window doesn't know the screen's scale and would read every icon at the
    // wrong size, then again. Desktop.qml has them read by then.
    property bool seen: false
    onVisibleChanged: if (!visible) warm = 0; else { seen = true; search.text = ""; category = "All"; page = 0; pageSpring.jump(0); search.forceActiveFocus() }
    function close() { Shell.launchpadOpen = false }
    function launch(e) { Apps.launch(e); close() }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.04, 0.05, 0.08, Theme.solid ? 0.94 : 0.32) }
    MouseArea {
        anchors.fill: parent
        onClicked: win.close()
        onWheel: ev => {
            // two fingers: the page is stuck to them, and flies on with their speed on release
            if (ev.pixelDelta.x !== 0 || ev.pixelDelta.y !== 0) {
                // the desktop slows scrolling down (scroll_factor); a page has to keep up with the hand
                pages.drag((Math.abs(ev.pixelDelta.x) >= Math.abs(ev.pixelDelta.y) ? ev.pixelDelta.x : ev.pixelDelta.y) * (Motion.spec("launchpad.finger").gain || 1))
                if (ev.phase === Qt.ScrollEnd) pages.release()
                return
            }
            if (ev.phase === Qt.ScrollEnd) { pages.release(); return }
            // a wheel: one page a notch
            if (Math.abs(ev.angleDelta.y) + Math.abs(ev.angleDelta.x) < 30) return
            win.page = Math.max(0, Math.min(win.pages - 1, win.page + ((ev.angleDelta.y || -ev.angleDelta.x) < 0 ? 1 : -1)))
        }
    }
    QtObject {
        id: pages
        property real speed: 0
        property real last: 0
        property bool held: false
        function drag(dx) {
            const now = Date.now(), dt = Math.max(0.004, (now - last) / 1000)
            if (!held) { held = true; speed = 0 }
            else speed += (dx / dt - speed) * (1 - Math.exp(-dt / 0.04))
            last = now
            const x = pageSpring.value, end = -(win.pages - 1) * win.width
            const beyond = x + dx > 0 || x + dx < end          // rubber band past the first / last page
            pageSpring.stop()
            pageSpring.velocity = 0
            pageSpring.value = x + (beyond ? dx * 0.35 : dx)
            letGo.restart()
        }
        function release() {
            if (!held) return
            held = false
            letGo.stop()
            const v = Date.now() - last > 80 ? 0 : speed
            // a flick turns the page however short it was; a slow drag does from a third of the way.
            // Never more than one page, and moving back towards the old one stays on it.
            const f = Motion.spec("launchpad.finger"), done = -pageSpring.value / win.width - win.page
            const dir = Math.abs(v) > (f.flick || 250) ? (v < 0 ? 1 : -1) : Math.abs(done) > (f.far || 0.33) ? Math.sign(done) : 0
            if (dir * done > 0) win.page = Math.max(0, Math.min(win.pages - 1, win.page + dir))
            pageSpring.from(pageSpring.value, v)
        }
    }
    Timer { id: letGo; interval: 90; onTriggered: pages.release() }     // no end event from this device
    Spring { id: pageSpring; target: -win.page * win.width; animate: win.visible && !resized.running; spec: Motion.spec("launchpad.page"); epsilon: 0.3 }
    Timer { id: resized; interval: 50 }
    onWidthChanged: resized.restart()

    Item {
        anchors.fill: parent
        scale: win.zoom + (1 - win.zoom) * win.t

        // search
        Popover {
            id: searchBox
            anchors.horizontalCenter: parent.horizontalCenter
            y: 56
            width: 300; height: 36; radius: 18
            tint: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.45)
            shadowStrength: 0.3
            MouseArea { anchors.fill: parent; onClicked: search.forceActiveFocus() }
            Glyph { id: sg; x: 12; anchors.verticalCenter: parent.verticalCenter; name: "magnifyingglass"; size: 14; color: Qt.rgba(1, 1, 1, 0.75) }
            TextInput {
                id: search
                anchors.left: sg.right; anchors.leftMargin: 8; anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.font; font.pixelSize: 14
                color: "white"
                clip: true
                selectByMouse: true; selectionColor: Theme.selection; selectedTextColor: Theme.accentText
                Accessible.role: Accessible.EditableText
                Accessible.name: "Search apps"
                Text { visible: !parent.text; text: "Search"; font: parent.font; color: Qt.rgba(1, 1, 1, 0.75) }
                Glyph {
                    visible: search.text !== ""
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    name: "xmark"; size: 11; color: Qt.rgba(1, 1, 1, 0.8)
                    Accessible.role: Accessible.Button
                    Accessible.name: "Clear search"
                    MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: search.text = "" }
                }
                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Escape) { if (text) text = ""; else win.close(); ev.accepted = true }
                    else if (ev.key === Qt.Key_Right && !text && win.sel < 0) { win.page = Math.min(win.pages - 1, win.page + 1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Left && !text && win.sel < 0) { win.page = Math.max(0, win.page - 1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Right) { win.sel = Math.min(win.apps.length - 1, win.sel + 1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Left) { win.sel = Math.max(0, win.sel - 1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Down) { win.sel = win.sel < 0 ? win.page * win.perPage : Math.min(win.apps.length - 1, win.sel + win.cols); ev.accepted = true }
                    else if (ev.key === Qt.Key_Up) { win.sel = Math.max(0, win.sel - win.cols); ev.accepted = true }
                    else if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && win.sel >= 0) { win.launch(win.apps[win.sel]); ev.accepted = true }
                }
            }
        }

        // category pills
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: searchBox.y + 52
            spacing: 6
            visible: !win.ql
            Repeater {
                model: win.categories.filter(c => !c.c.length || Apps.grid.some(e => (e.categories || []).some(x => c.c.includes(x))))
                Rectangle {
                    id: pill
                    required property var modelData
                    width: pt.implicitWidth + 24; height: 28; radius: 14
                    color: win.category === modelData.n ? Qt.rgba(1, 1, 1, 0.85) : (pm.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12))
                    Text {
                        textFormat: Text.PlainText
                        id: pt; anchors.centerIn: parent
                        text: pill.modelData.n
                        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium
                        color: win.category === pill.modelData.n ? "black" : "white"
                    }
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.n
                    Accessible.checked: win.category === modelData.n
                    Accessible.onPressAction: win.category = modelData.n
                    MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: win.category = pill.modelData.n }
                }
            }
        }

        // pages
        Item {
            id: pagesView
            x: (win.width - win.cols * 150) / 2
            y: 190
            width: win.cols * 150
            height: win.rows * 150
            clip: false
            Row {
                x: pageSpring.value
                spacing: win.width - pagesView.width
                Repeater {
                    model: win.pages
                    Grid {
                        id: pg
                        required property int index
                        columns: win.cols
                        // pages in sight are always drawn; the others join one by one once the grid stands
                        readonly property real away: Math.abs(index + pageSpring.value / Math.max(1, win.width))
                        visible: away < 0.9999 || index < win.warm
                        width: pagesView.width; height: pagesView.height
                        Repeater {
                            model: win.apps.slice(pg.index * win.perPage, (pg.index + 1) * win.perPage)
                            Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property int gi: pg.index * win.perPage + index
                                width: 150; height: 150
                                Accessible.role: Accessible.Button
                                Accessible.name: Apps.displayName(modelData)
                                Accessible.onPressAction: win.launch(modelData)
                                Rectangle {
                                    anchors.centerIn: iconImg
                                    width: 104; height: 104; radius: 24
                                    color: Qt.rgba(1, 1, 1, 0.18)
                                    visible: win.sel === cell.gi
                                }
                                Image {
                                    id: iconImg
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 14
                                    width: 88; height: 88
                                    source: win.seen ? Apps.entryIcon(cell.modelData) : ""
                                    sourceSize: Qt.size(176, 176)
                                    mipmap: true
                                    asynchronous: true
                                    scale: pressSpring.value
                                    Spring { id: pressSpring; target: cm.pressed ? 0.92 : 1; spec: Motion.spec("launchpad.press"); epsilon: 0.002 }
                                }
                                Text {
                                    textFormat: Text.PlainText
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 108
                                    width: 140
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: Apps.displayName(cell.modelData)
                                    font.family: Theme.font; font.pixelSize: 13
                                    color: "white"
                                    // a blurred shadow meant an off-screen picture for each of 160 names,
                                    // and 90 ms of waiting whenever the grid opened
                                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.4)
                                }
                                MouseArea {
                                    id: cm
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    hoverEnabled: true
                                    onClicked: win.launch(cell.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            visible: win.apps.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: pagesView.y + 120; width: 420
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            text: win.ql ? "No apps match “" + search.text.trim() + "”" : "No apps here"
            font.family: Theme.font; font.pixelSize: 17; font.weight: Font.Medium
            color: "white"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.4)
        }

        // page dots
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: pagesView.y + pagesView.height + 30
            spacing: 10
            visible: win.pages > 1
            Repeater {
                model: win.pages
                Rectangle {
                    required property int index
                    width: 8; height: 8; radius: 4
                    color: index === win.page ? "white" : Qt.rgba(1, 1, 1, 0.45)
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: win.page = parent.index }
                }
            }
        }
    }

    // read by motion/Probe.qml
    Component.onCompleted: Shell.probed["launchpad"] = win
    function probeState() { return [t, pageSpring.value] }
}
