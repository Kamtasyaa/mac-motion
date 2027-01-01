import QtQuick
import qs.config

// The name of a control without a text, when the pointer rests on it: put one inside the control.
// It is drawn in the control's window, under it (above it where there is no room).
Item {
    id: root
    property string text
    property Item of: parent
    property bool shown: false
    HoverHandler { id: over; parent: root.of; onHoveredChanged: if (hovered) wait.restart(); else { wait.stop(); root.shown = false } }
    Timer { id: wait; interval: 700; onTriggered: root.shown = root.text !== "" }
    Rectangle {
        id: box
        parent: root.of.Window.contentItem ?? root
        visible: root.shown && root.of.visible
        z: 1000
        readonly property point at: visible ? root.of.mapToItem(parent, root.of.width / 2, root.of.height) : Qt.point(0, 0)
        width: t.implicitWidth + 14; height: t.implicitHeight + 7
        x: Math.round(Math.max(4, Math.min(at.x - width / 2, (parent ? parent.width : 0) - width - 4)))
        y: Math.round(parent && at.y + height + 8 > parent.height ? at.y - root.of.height - height - 6 : at.y + 6)
        radius: 6
        color: Theme.dark ? "#3a3a3c" : "#f6f6f6"
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, Theme.strong ? 0.5 : 0.14) : Qt.rgba(0, 0, 0, Theme.strong ? 0.5 : 0.14)
        Text { textFormat: Text.PlainText; id: t; anchors.centerIn: parent; text: root.text; font.family: Theme.font; font.pixelSize: 11; color: Theme.text }
    }
}
