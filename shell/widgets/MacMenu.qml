pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.config
import qs.services

// A macOS dropdown menu: glass panel, rounded accent highlight, shortcut column,
// submenus on hover / →, keyboard navigation, and the Help menu's search field.
Item {
    id: root

    property var items: []
    property int minWidth: 180
    property int current: -1
    property bool isSub: false
    property Item parentMenu: null
    property Item childMenu: null
    property string query: ""
    property real availRight: 100000      // right edge of the screen, in window coordinates
    property real availBottom: 100000
    readonly property var searchResults: query ? Menus.searchItems(query) : []
    readonly property var shown: {
        const base = items || []
        if (!searchResults.length) return base
        return base.concat([{ sep: true }], searchResults.map(r => Object.assign({}, r, { text: r.text, sub: r.path })))
    }
    signal done()

    readonly property int pad: Theme.menuPad
    property real maxHeight: 100000      // what fits on the screen; a longer menu scrolls
    readonly property int maxWidth: 460  // longer texts lose their middle
    width: Math.min(maxWidth, Math.max(minWidth, measured + pad * 2))
    height: Math.min(col.implicitHeight + pad * 2, maxHeight)
    Accessible.role: Accessible.PopupMenu

    property real measured: 0
    function remeasure() {
        let w = 0
        for (let i = 0; i < rep.count; i++) {
            const it = rep.itemAt(i)
            if (it) w = Math.max(w, it.naturalWidth)
        }
        measured = w
    }
    onShownChanged: Qt.callLater(remeasure)

    function trigger(it) {
        if (!it || it.sep || it.header || it.search || it.enabled === false) return
        if (it.submenu) return
        SettingsMenu.close()
        Shell.closePopup()
        root.done()
        if (it.action) Qt.callLater(it.action)
    }
    function selectable(i) {
        const it = shown[i]
        return it && !it.sep && !it.header && !it.search && it.enabled !== false
    }
    function reveal() {
        const it = rep.itemAt(current)
        if (it) view.contentY = Math.max(0, Math.min(it.y, Math.max(view.contentY, it.y + it.height - view.height)))
    }
    // typing the start of an item's name goes there
    property string typed: ""
    Timer { id: typedOut; interval: 900; onTriggered: root.typed = "" }
    function typeAhead(ch) {
        typed += ch.toLocaleLowerCase()
        typedOut.restart()
        for (let n = 0; n < shown.length; n++) {
            const i = (Math.max(0, current) + n) % shown.length
            if (selectable(i) && (shown[i].text || "").toLocaleLowerCase().startsWith(typed)) { current = i; reveal(); return }
        }
    }
    function move(d) { step(d); reveal() }
    function step(d) {
        let i = current < 0 && d < 0 ? 0 : current
        for (let n = 0; n < shown.length; n++) {
            i = (i + d + shown.length) % shown.length
            if (selectable(i)) { current = i; return }
        }
    }

    // keyboard (the popup layer forwards keys to the deepest open menu)
    function key(event) {
        if (childMenu && childMenu.visible) return childMenu.key(event)
        switch (event.key) {
        case Qt.Key_Down: move(1); return true
        case Qt.Key_Up: move(-1); return true
        case Qt.Key_Home: current = -1; move(1); return true
        case Qt.Key_End: current = 0; move(-1); return true
        case Qt.Key_Right: {
            const it = shown[current]
            if (it && it.submenu) { openSub(current, true); return true }
            return false
        }
        case Qt.Key_Left: if (isSub && parentMenu) { parentMenu.closeSub(); return true } return false
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
            if (current >= 0) {
                const it = shown[current]
                if (it.submenu) openSub(current, true); else trigger(it)
            }
            return true
        }
        if (event.text && event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { typeAhead(event.text); return true }
        return false
    }

    // ---- submenu --------------------------------------------------------------------------
    property int subIndex: -1
    property bool subKeyboard: false
    function openSub(i, viaKeys) {
        subIndex = i
        subKeyboard = !!viaKeys
        subLoader.active = true
    }
    function closeSub() { subIndex = -1; subLoader.active = false }
    onCurrentChanged: {
        if (current !== subIndex && subIndex >= 0) subCloseTimer.restart()
    }
    Timer {
        id: subCloseTimer; interval: 180
        onTriggered: if (root.current !== root.subIndex && root.current >= 0) root.closeSub()
    }
    Timer {
        id: subOpenTimer; interval: 120
        property int idx: -1
        onTriggered: if (root.current === idx) root.openSub(idx, false)
    }

    // ---- panel ----------------------------------------------------------------------------
    RectangularShadow {
        anchors.fill: bg
        radius: bg.radius
        blur: 28
        spread: -2
        offset.y: 10
        color: Qt.rgba(0, 0, 0, Theme.glassPlugin ? (Theme.dark ? 0.26 : 0.18) : Theme.dark ? 0.45 : 0.22)
    }
    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Theme.menuRadius
        color: Theme.menu
        Glass { anchors.fill: parent; radius: parent.radius }
    }

    Flickable {
        id: view
        x: root.pad; y: root.pad
        width: root.width - root.pad * 2; height: root.height - root.pad * 2
        contentHeight: col.implicitHeight
        interactive: contentHeight > height + 1
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
    Column {
        id: col
        width: view.width

        Repeater {
            id: rep
            model: root.shown
            onItemAdded: Qt.callLater(root.remeasure)

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property var it: modelData
                readonly property bool enabledItem: it.enabled !== false
                readonly property bool hl: root.current === index && enabledItem && !it.sep && !it.header && !it.search
                width: col.width
                height: it.sep ? 11 : it.search ? 34 : (it.sub ? 36 : Theme.menuItemHeight)
                Accessible.role: it.sep ? Accessible.Separator : Accessible.MenuItem
                Accessible.name: (it.text || "") + (it.key ? ", " + it.key : "")
                Accessible.checked: it.checked === true
                Accessible.ignored: it.search === true
                Accessible.onPressAction: root.trigger(it)
                readonly property real naturalWidth: it.sep ? 0
                    : it.search ? 220
                    : 24 + label.implicitWidth + (it.key ? keyLabel.implicitWidth + 36 : 16) + (it.submenu ? 18 : 0) + (it.icon ? 22 : 0) + 6

                // separator
                Rectangle {
                    visible: row.it.sep === true
                    anchors.verticalCenter: parent.verticalCenter
                    x: 10; width: parent.width - 20; height: 1
                    color: Theme.separator
                }

                // search field (Help menu)
                Rectangle {
                    visible: row.it.search === true
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 7
                    color: Theme.fill
                    border.width: searchInput.activeFocus ? 2 : 0
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5)
                    Glyph { id: mg; name: "magnifyingglass"; size: 13; color: Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter; x: 8 }
                    TextInput {
                        id: searchInput
                        anchors.left: mg.right; anchors.leftMargin: 6; anchors.right: parent.right; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: Theme.font; font.pixelSize: 13
                        color: Theme.text
                        selectionColor: Theme.accent
                        clip: true
                        enabled: row.it.search === true
                        focus: row.it.search === true
                        onTextChanged: root.query = text
                        Keys.onPressed: ev => {
                            if (ev.key === Qt.Key_Down || ev.key === Qt.Key_Up || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                                if (root.current < 0 && ev.key === Qt.Key_Down) root.move(1)
                                else root.key(ev)
                                ev.accepted = true
                            }
                        }
                        Text {
                            visible: !parent.text
                            text: "Search"
                            font: parent.font
                            color: Theme.textTertiary
                        }
                        Component.onCompleted: if (row.it.search) forceActiveFocus()
                    }
                }

                // highlight
                Rectangle {
                    anchors.fill: parent
                    visible: row.hl
                    radius: Theme.menuItemRadius
                    color: Theme.selection
                }

                Text {
                    textFormat: Text.PlainText
                    visible: row.it.checked === true || row.it.dot === true
                    x: 7
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.it.checked ? "✓" : "◆"
                    font.family: Theme.font
                    font.pixelSize: row.it.checked ? 13 : 7
                    font.weight: Font.DemiBold
                    color: row.hl ? Theme.accentText : Theme.text
                }
                Image {
                    id: icon
                    visible: !!row.it.icon
                    source: row.it.icon || ""
                    x: 22; width: 16; height: 16
                    sourceSize: Qt.size(32, 32)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    id: words
                    readonly property real room: row.width - x - (keyLabel.visible ? keyLabel.implicitWidth + 24 : row.it.submenu ? 28 : 8)
                    x: row.it.icon ? 44 : (row.it.header ? 10 : 22)
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.it.sep && !row.it.search
                    Text {
                        textFormat: Text.PlainText
                        id: label
                        text: row.it.text || ""
                        width: Math.min(implicitWidth, words.room); elide: Text.ElideMiddle
                        font.family: Theme.font
                        font.pixelSize: row.it.header ? 11 : 13
                        font.weight: row.it.header ? Font.DemiBold : Font.Normal
                        color: row.hl ? Theme.accentText
                             : row.it.header ? Theme.textSecondary
                             : row.enabledItem ? Theme.text : Theme.textDisabled
                    }
                    Text {
                        textFormat: Text.PlainText
                        visible: !!row.it.sub
                        text: row.it.sub || ""
                        width: Math.min(implicitWidth, words.room); elide: Text.ElideMiddle
                        font.family: Theme.font
                        font.pixelSize: 11
                        color: row.hl ? Theme.accentText : Theme.textSecondary
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    id: keyLabel
                    visible: !!row.it.key && !row.it.submenu
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.it.key || ""
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: row.hl ? Theme.accentText : (row.enabledItem ? Theme.textSecondary : Theme.textDisabled)
                }
                Glyph {
                    visible: !!row.it.submenu
                    name: "chevron.right"
                    size: 10
                    weight: 1.2
                    color: row.hl ? Theme.accentText : (row.enabledItem ? Theme.textSecondary : Theme.textDisabled)
                    anchors.right: parent.right
                    anchors.rightMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !row.it.sep && !row.it.search
                    onEntered: {
                        if (row.it.header) return
                        root.current = row.index
                        if (row.it.submenu && row.enabledItem) { subOpenTimer.idx = row.index; subOpenTimer.restart() }
                    }
                    onExited: if (root.current === row.index && root.subIndex !== row.index) root.current = -1
                    onClicked: {
                        if (row.it.submenu && row.enabledItem) root.openSub(row.index, false)
                        else root.trigger(row.it)
                    }
                }
            }
        }
    }
    }
    // more above / below
    component More: Rectangle {
        property bool up: false
        visible: view.interactive && (up ? !view.atYBeginning : !view.atYEnd)
        x: root.pad; width: view.width; height: 18; radius: Theme.menuItemRadius
        y: up ? root.pad : root.height - root.pad - height
        color: Theme.dark ? "#2a2a2c" : "#ececec"
        Glyph { anchors.centerIn: parent; name: parent.up ? "chevron.up" : "chevron.down"; size: 9; color: Theme.textSecondary }
        HoverHandler { id: over }
        Timer { running: over.hovered && parent.visible; interval: 16; repeat: true; onTriggered: view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + (parent.up ? -5 : 5))) }
    }
    More { up: true }
    More {}

    Loader {
        id: subLoader
        active: false
        readonly property Item anchorRow: root.subIndex >= 0 ? rep.itemAt(root.subIndex) : null
        readonly property real subW: item ? item.width : 200
        x: (root.mapToItem(null, root.width, 0).x + subW > root.availRight) ? -subW + 4 : root.width - 4
        // beside its row, moved up as far as it must to stay on the screen
        y: {
            if (!anchorRow) return 0
            const top = root.mapToItem(null, 0, 0).y, want = anchorRow.y - view.contentY
            return Math.min(want, Math.max(Theme.barHeight + 3 - top, root.availBottom - top - (item ? item.height : 0)))
        }
        source: active ? Qt.resolvedUrl("MacMenu.qml") : ""
        onLoaded: {
            item.isSub = true
            item.parentMenu = root
            item.availRight = Qt.binding(() => root.availRight)
            item.availBottom = Qt.binding(() => root.availBottom)
            item.maxHeight = Qt.binding(() => root.availBottom - Theme.barHeight - 3)
            item.items = Qt.binding(() => root.subIndex >= 0 && root.shown[root.subIndex] ? (root.shown[root.subIndex].submenu || []) : [])
            if (root.subKeyboard) item.move(1)
            item.done.connect(root.done)
            root.childMenu = item
        }
        onActiveChanged: if (!active) root.childMenu = null
    }
}
