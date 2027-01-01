import QtQuick
import QtQuick.Effects
import qs.config
import qs.motion

// macOS toggle switch (accent when on).
Item {
    id: root
    property bool checked: false        // the truth; what is drawn runs ahead of it after a click
    property bool small: false
    property string label               // for a screen reader; SRow fills it in
    signal toggled(bool on)
    property bool shown: checked
    onCheckedChanged: shown = checked
    implicitWidth: small ? 26 : 38
    implicitHeight: small ? 15 : 22
    opacity: enabled ? 1 : 0.4

    function flip() {
        shown = !shown
        settle.restart()
        toggled(shown)
    }
    Timer { id: settle; interval: 4000; onTriggered: root.shown = root.checked }     // it didn't take: back

    activeFocusOnTab: true
    Keys.onPressed: ev => {
        if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { if (!ev.isAutoRepeat) flip(); ev.accepted = true }
    }
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checkable: true
    Accessible.checked: shown
    Accessible.onToggleAction: flip()
    Accessible.onPressAction: flip()

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Theme.switchOff
        border.width: Theme.strong ? 1 : 0
        border.color: Theme.controlBorder
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.accent; opacity: Math.max(0, Math.min(1, knobSpring.value)) }
        FocusRing { of: root }
    }
    Rectangle {
        id: knob
        // stretched towards the other side while pressed
        property real stretch: press.pressed ? (root.small ? 2 : 4) : 0
        Behavior on stretch { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
        width: root.height - 4 + stretch; height: root.height - 4; radius: height / 2
        y: 2
        x: 2 + (root.width - width - 4) * knobSpring.value
        Spring { id: knobSpring; target: root.shown ? 1 : 0; spec: Motion.spec("switch.knob"); epsilon: 0.005 }
        color: "#ffffff"
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.2; shadowVerticalOffset: 1; shadowColor: Qt.rgba(0, 0, 0, 0.25) }
    }
    MouseArea {
        id: press
        anchors.fill: parent
        anchors.margins: -5                 // at least 28 high, as the guide asks
        onClicked: root.flip()
    }
}
