import QtQuick
import qs.config

// A plain row inside a status menu / panel ("Wi-Fi Settings…"): hover fill, click, Tab and Return.
Item {
    id: root
    property string text
    property string detail
    property bool bold: false
    property bool enabledRow: true
    property bool accentHover: false
    property bool checkColumn: false    // leaves room for a check mark, so the texts line up
    property bool checked: false
    signal clicked()
    readonly property bool hot: enabledRow && (mouse.containsMouse || activeFocus)
    readonly property color ink: !enabledRow ? Theme.textSecondary      // a fact, not a dimmed command
        : hot && accentHover ? Theme.accentText : Theme.text
    implicitHeight: 26
    implicitWidth: parent ? parent.width : 200

    activeFocusOnTab: enabledRow
    Keys.onPressed: ev => {
        if (ev.key === Qt.Key_Space || ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { clicked(); ev.accepted = true }
    }
    Accessible.role: Accessible.MenuItem
    Accessible.name: text + (detail ? ", " + detail : "")
    Accessible.checked: checked
    Accessible.onPressAction: if (enabledRow) clicked()

    Rectangle {
        anchors.fill: parent
        radius: 7
        color: root.accentHover ? Theme.selection : Theme.fillStrong
        visible: root.hot
    }
    Glyph {
        visible: root.checked
        x: 9; anchors.verticalCenter: parent.verticalCenter
        name: "checkmark"; size: 11; color: root.ink
    }
    Text {
        textFormat: Text.PlainText
        x: root.checkColumn ? 26 : 10
        width: Math.min(implicitWidth, parent.width - x - (root.detail ? det.width + 20 : 10))
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        elide: Text.ElideRight
        font.family: Theme.font; font.pixelSize: 13
        font.weight: root.bold ? Font.DemiBold : Font.Normal
        color: root.ink
    }
    Text {
        textFormat: Text.PlainText
        id: det
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.detail
        font.family: Theme.font; font.pixelSize: 13
        color: root.hot && root.accentHover ? Theme.accentText : Theme.textSecondary
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; enabled: root.enabledRow; onClicked: root.clicked() }
}
