import QtQuick
import qs.config

// The ring around the control the keyboard is on. A click never moves the keyboard focus to a control,
// so the ring only shows for someone using Tab.
Rectangle {
    property Item of: parent
    property real gap: 2
    anchors.fill: parent
    anchors.margins: -gap - border.width
    visible: of.activeFocus
    radius: (parent.radius ?? 6) + gap + border.width
    color: "transparent"
    border.width: Theme.strong ? 3 : 2
    border.color: Theme.accent
}
