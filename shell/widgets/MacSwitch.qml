import QtQuick
import QtQuick.Effects
import qs.config
import qs.motion

// macOS toggle switch (accent when on).
Item {
    id: root
    property bool checked: false
    property bool small: false
    signal toggled(bool on)
    implicitWidth: small ? 26 : 38
    implicitHeight: small ? 15 : 22
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.switchOff
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.accent; opacity: Math.max(0, Math.min(1, knobSpring.value)) }
    }
    Rectangle {
        id: knob
        // stretched towards the other side while pressed
        property real stretch: press.pressed ? (root.small ? 2 : 4) : 0
        Behavior on stretch { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
        width: root.height - 4 + stretch; height: root.height - 4; radius: height / 2
        y: 2
        x: 2 + (root.width - width - 4) * knobSpring.value
        Spring { id: knobSpring; target: root.checked ? 1 : 0; spec: Motion.spec("switch.knob"); epsilon: 0.005 }
        color: "#ffffff"
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.2; shadowVerticalOffset: 1; shadowColor: Qt.rgba(0, 0, 0, 0.25) }
    }
    MouseArea {
        id: press
        anchors.margins: -3
        anchors.fill: parent
        onClicked: { root.checked = !root.checked; root.toggled(root.checked) }
    }
}
