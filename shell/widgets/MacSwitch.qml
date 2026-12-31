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
        width: root.height - 4; height: width; radius: width / 2
        y: 2
        x: 2 + (root.width - width - 4) * knobSpring.value
        Spring { id: knobSpring; target: root.checked ? 1 : 0; spec: Motion.spec("switch.knob"); epsilon: 0.005 }
        color: "#ffffff"
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.2; shadowVerticalOffset: 1; shadowColor: Qt.rgba(0, 0, 0, 0.25) }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: { root.checked = !root.checked; root.toggled(root.checked) }
    }
}
