import QtQuick
import qs.config
import qs.widgets

Rectangle {
    id: root
    property string text
    property bool primary: false
    signal clicked()
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    Keys.onPressed: ev => {
        if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { clicked(); ev.accepted = true }
    }
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: clicked()
    FocusRing {}
    implicitWidth: t.implicitWidth + 24
    implicitHeight: 24
    radius: 7
    color: primary ? Theme.selection : Theme.control
    border.width: primary ? 0 : 1
    border.color: Theme.controlBorder
    Rectangle {
        anchors.fill: parent; radius: parent.radius
        color: m.pressed ? "black" : Theme.dark || root.primary ? "white" : "black"
        opacity: m.pressed ? 0.12 : m.containsMouse ? 0.06 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }
    Text { textFormat: Text.PlainText; id: t; anchors.centerIn: parent; text: root.text; font.family: Theme.font; font.pixelSize: 13; font.weight: root.primary ? Font.Medium : Font.Normal; color: root.primary ? Theme.accentText : Theme.text }
    MouseArea { id: m; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; onClicked: root.clicked() }
}
