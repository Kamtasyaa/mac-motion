import QtQuick
import qs.config
import qs.widgets

// One row in a group: label (+ sub) left, control right, hairline below unless last.
Item {
    id: root
    property string label
    property string sub
    property string iconSource
    property color iconColor: "transparent"
    property string glyph
    property bool last: false
    property bool chevron: false
    default property alias trailing: right.data
    signal clicked()
    width: parent ? parent.width : 460
    // the control in the row says the row's name to a screen reader
    Component.onCompleted: { for (const c of right.children) if (c.label === "") c.label = Qt.binding(() => root.label) }
    activeFocusOnTab: chevron
    Keys.onPressed: ev => {
        if (chevron && (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter)) { clicked(); ev.accepted = true }
    }
    Accessible.role: chevron ? Accessible.Button : Accessible.Row
    Accessible.name: label + (sub ? ", " + sub : "")
    Accessible.onPressAction: if (chevron) clicked()
    Rectangle {
        anchors.fill: parent; anchors.margins: 3; radius: 9
        color: Theme.fill
        visible: root.chevron && (over.containsMouse || root.activeFocus)
        FocusRing { of: root; gap: -2 }
    }
    height: Math.max(sub ? 50 : 40, right.childrenRect.height + 16)

    Rectangle {
        id: ic
        visible: root.glyph !== "" || root.iconSource !== ""
        x: 12; anchors.verticalCenter: parent.verticalCenter
        width: 26; height: 26; radius: 7
        color: root.iconColor
        Glyph { visible: root.glyph !== ""; anchors.centerIn: parent; name: root.glyph; size: 15; color: "white" }
        Image { visible: root.iconSource !== ""; anchors.fill: parent; source: root.iconSource; sourceSize: Qt.size(52, 52) }
    }
    Column {
        anchors.left: ic.visible ? ic.right : parent.left
        anchors.leftMargin: ic.visible ? 10 : 14
        anchors.right: right.left; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.label
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.text
        }
        Text {
            textFormat: Text.PlainText
            visible: root.sub !== ""
            width: parent.width
            text: root.sub
            elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 11
            color: Theme.textSecondary
        }
    }
    Row {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: root.chevron ? 30 : 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
    Glyph {
        visible: root.chevron
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
        name: "chevron.right"; size: 11; color: Theme.textTertiary
    }
    MouseArea { id: over; anchors.fill: parent; z: -1; hoverEnabled: true; enabled: root.chevron; onClicked: root.clicked() }
    Rectangle {
        visible: !root.last
        anchors.bottom: parent.bottom
        x: ic.visible ? 48 : 14
        width: parent.width - x - 14; height: 1
        color: Theme.separator
    }
}
