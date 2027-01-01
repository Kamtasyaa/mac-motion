import QtQuick
import qs.config
import qs.widgets

// Segmented control.
Rectangle {
    id: root
    property var options: []          // [{ text, value }]
    property var value
    signal picked(var value)
    property string label               // for a screen reader; SRow fills it in
    opacity: enabled ? 1 : 0.4
    function step(d) {
        const i = options.findIndex(o => o.value === value) + d
        if (i >= 0 && i < options.length) picked(options[i].value)
    }
    activeFocusOnTab: true
    Keys.onPressed: ev => {
        if (ev.key === Qt.Key_Right || ev.key === Qt.Key_Left) { step(ev.key === Qt.Key_Right ? 1 : -1); ev.accepted = true }
    }
    Accessible.role: Accessible.PageTabList
    Accessible.name: label
    FocusRing {}
    implicitWidth: row.implicitWidth + 4
    implicitHeight: 24
    radius: 7
    color: Theme.fillStrong
    Row {
        id: row
        x: 2; anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: root.options
            Rectangle {
                id: seg
                required property var modelData
                width: Math.max(56, st.implicitWidth + 20); height: 20; radius: 6
                color: root.value === modelData.value ? Theme.control : "transparent"
                border.width: root.value === modelData.value ? 0.5 : 0
                border.color: Theme.controlBorder
                Text { textFormat: Text.PlainText; id: st; anchors.centerIn: parent; text: seg.modelData.text; font.family: Theme.font; font.pixelSize: 12; color: Theme.text }
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.text
                Accessible.checked: root.value === modelData.value
                Accessible.onPressAction: root.picked(modelData.value)
                MouseArea { anchors.fill: parent; anchors.topMargin: -4; anchors.bottomMargin: -4; onClicked: root.picked(seg.modelData.value) }
            }
        }
    }
}
