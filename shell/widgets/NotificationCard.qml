pragma ComponentBehavior: Bound
import QtQuick
import qs.config
import qs.services

// One notification (banner or Notification Center): glass card, app icon, title, body, time,
// the close button on hover, and a stack edge when more from the same app are behind it.
Item {
    id: root
    property var item
    property int stackCount: 1
    property bool banner: false
    signal closed()
    signal expand()                     // a stack was clicked
    readonly property bool hovered: hov.hovered
    readonly property var choices: (item && item.actions ? Array.from(item.actions) : []).filter(a => a.identifier !== "default" && a.text).slice(0, 3)
    function act() {
        if (stackCount > 1 && !banner) { expand(); return }
        Notifs.invoke(item, null)
        closed()
    }
    function shut() { stackCount > 1 && !banner ? Notifs.clearApp(item.app) : Notifs.dismiss(item) }
    activeFocusOnTab: !banner
    Keys.onPressed: ev => {
        if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) act()
        else if (ev.key === Qt.Key_Delete || ev.key === Qt.Key_Backspace) shut()
        else return
        ev.accepted = true
    }
    Accessible.role: Accessible.Notification
    Accessible.name: item ? item.app + ", " + item.title + ", " + item.body.replace(/<[^>]*>/g, "") : ""
    Accessible.onPressAction: act()
    HoverHandler { id: hov }
    implicitWidth: 356
    implicitHeight: card.height + (stackCount > 1 ? 8 : 0)

    Repeater {
        model: Math.min(2, root.stackCount - 1)
        Rectangle {
            required property int index
            anchors.horizontalCenter: card.horizontalCenter
            y: card.height - 14 + (index + 1) * 4
            width: card.width - (index + 1) * 16; height: 14
            radius: 10
            color: Theme.glassPlugin ? Qt.alpha(Theme.popover, 0.45) : Theme.popover
            opacity: 0.8 - index * 0.25
        }
    }

    Popover {
        id: card
        width: root.width
        height: Math.max(66, content.implicitHeight + 24) + (root.choices.length ? 34 : 0)
        FocusRing { of: root }
        radius: 22

        Image {
            id: icon
            x: 12; y: 13
            width: 36; height: 36
            source: root.item ? root.item.icon : ""
            sourceSize: Qt.size(72, 72)
            fillMode: Image.PreserveAspectFit
            Glyph { visible: icon.status !== Image.Ready; anchors.centerIn: parent; name: "bell.fill"; size: 22; color: Theme.textSecondary }
        }
        Column {
            id: content
            anchors.left: icon.right; anchors.leftMargin: 10
            anchors.right: thumb.visible ? thumb.left : parent.right
            anchors.rightMargin: 12
            y: 12
            spacing: 1
            Item {
                width: parent.width; height: title.implicitHeight
                Text {
                    textFormat: Text.PlainText
                    id: title
                    width: parent.width - time.implicitWidth - 8
                    text: root.item ? (root.item.title || root.item.app) : ""
                    elide: Text.ElideRight
                    font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
                    color: Theme.text
                }
                Text {
                    textFormat: Text.PlainText
                    id: time
                    anchors.right: parent.right
                    text: root.item ? Notifs.ago(root.item.time) : ""
                    font.family: Theme.font; font.pixelSize: 11
                    color: Theme.textSecondary
                }
            }
            Text {
                width: parent.width
                text: root.item ? root.item.body.replace(/<img[^>]*>/gi, "") : ""     // no pictures from the net
                visible: text !== ""
                wrapMode: Text.Wrap
                maximumLineCount: root.banner ? 2 : 4
                elide: Text.ElideRight
                textFormat: Text.StyledText
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.text
            }
            Text {
                textFormat: Text.PlainText
                visible: root.stackCount > 1
                text: (root.stackCount - 1) + " more notification" + (root.stackCount > 2 ? "s" : "")
                font.family: Theme.font; font.pixelSize: 11
                color: Theme.textSecondary
            }
        }
        Image {
            id: thumb
            visible: !!(root.item && root.item.image)
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 40; height: 40
            source: root.item ? root.item.image : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(80, 80)
        }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: ev => {
                if (ev.button === Qt.RightButton) { Notifs.dismiss(root.item); return }
                root.act()
            }
        }
        // what the app offers to do about it
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.bottom: parent.bottom; anchors.bottomMargin: 11
            spacing: 6
            Repeater {
                model: root.choices
                Rectangle {
                    id: ch
                    required property var modelData
                    function go() { Notifs.invoke(root.item, modelData); root.closed() }
                    width: Math.min((card.width - 70) / Math.max(1, root.choices.length), cht.implicitWidth + 22); height: 24; radius: 12
                    color: chm.pressed || chm.containsMouse ? Theme.fillStrong : Theme.fill
                    border.width: Theme.strong ? 1 : 0; border.color: Theme.controlBorder
                    activeFocusOnTab: !root.banner
                    Keys.onPressed: ev => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(ev.key)) { go(); ev.accepted = true } }
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.text
                    Accessible.onPressAction: go()
                    FocusRing {}
                    Text { textFormat: Text.PlainText; id: cht; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 16); elide: Text.ElideRight; text: ch.modelData.text; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.text }
                    MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; onClicked: ch.go() }
                }
            }
        }
        // close button (top-left, on hover)
        Rectangle {
            visible: root.hovered || root.activeFocus
            x: -6; y: -6
            width: 20; height: 20; radius: 10
            color: Theme.menu
            border.width: 0.5; border.color: Theme.outline
            Glyph { anchors.centerIn: parent; name: "xmark"; size: 9; weight: 1.4; color: Theme.textSecondary }
            MouseArea {
                id: closeMouse
                anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                onClicked: root.shut()
            }
        }
    }
}
