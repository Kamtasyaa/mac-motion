import QtQuick
import qs.config

Rectangle {
    id: root
    property string text
    property bool primary: false
    signal clicked()
    implicitWidth: t.implicitWidth + 24
    implicitHeight: 24
    radius: 7
    color: primary ? Theme.accent : Theme.control
    border.width: primary ? 0 : 1
    border.color: Theme.controlBorder
    Rectangle {
        anchors.fill: parent; radius: parent.radius
        color: m.pressed ? "black" : Theme.dark || root.primary ? "white" : "black"
        opacity: m.pressed ? 0.12 : m.containsMouse ? 0.06 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }
    Text { id: t; anchors.centerIn: parent; text: root.text; font.family: Theme.font; font.pixelSize: 13; color: root.primary ? "white" : Theme.text }
    MouseArea { id: m; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; onClicked: root.clicked() }
}
