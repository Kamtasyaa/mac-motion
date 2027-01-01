import QtQuick
import qs.config

// Control Center slider: a capsule track that fills with white, glyph on the left.
Item {
    id: root
    property real value: 0.5
    property string glyph: ""
    property string glyphEnd: ""
    property real trackHeight: 24
    property string label               // for a screen reader
    property real step: 0.0625          // one key press: the 16 steps of the volume keys
    signal moved(real v)
    // what is drawn: the finger's place while it holds the knob, else the value
    property real shown: value
    onValueChanged: if (!area.pressed && !settle.running) shown = value
    Timer { id: settle; interval: 600; onTriggered: root.shown = root.value }
    function set(v) {
        shown = Math.max(0, Math.min(1, v))
        if (!area.pressed) settle.restart()
        moved(shown)
    }
    opacity: enabled ? 1 : 0.4

    activeFocusOnTab: true
    Keys.onPressed: ev => {
        const k = ev.key
        if (k === Qt.Key_Right) set(shown + step)
        else if (k === Qt.Key_Left) set(shown - step)
        else if (k === Qt.Key_Home) set(0)
        else if (k === Qt.Key_End) set(1)
        else return
        ev.accepted = true
    }
    Accessible.role: Accessible.Slider
    Accessible.name: label
    Accessible.description: Math.round(shown * 100) + "%"
    Accessible.onIncreaseAction: set(shown + step)
    Accessible.onDecreaseAction: set(shown - step)
    implicitHeight: trackHeight
    implicitWidth: 200

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
        border.width: Theme.strong ? 1 : 0
        border.color: Theme.controlBorder
        Rectangle {
            id: fillBar
            height: parent.height
            width: Math.max(parent.height, parent.width * root.shown)
            radius: height / 2
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.92) : "#ffffff"
            border.width: Theme.dark ? 0 : 0.5
            border.color: Qt.rgba(0, 0, 0, 0.08)
        }
        Rectangle {
            // knob shadow edge like Tahoe's thumb
            x: fillBar.width - height
            width: height; height: parent.height; radius: height / 2
            color: "#ffffff"
            border.width: 0.5
            border.color: Qt.rgba(0, 0, 0, 0.14)
        }
    }
    FocusRing { of: root; radius: height / 2 }
    Glyph {
        visible: root.glyph !== ""
        name: root.glyph
        size: 14
        x: 7
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(0, 0, 0, 0.55)
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        function setFrom(x) {
            root.set(x / width)
        }
        onReleased: settle.restart()
        onPressed: ev => setFrom(ev.x)
        onPositionChanged: ev => { if (pressed) setFrom(ev.x) }
        onWheel: ev => root.set(root.shown + ev.angleDelta.y / 120 * 0.05)
    }
}
