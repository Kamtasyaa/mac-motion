import QtQuick
import qs.widgets

// Pictures or colours to choose one from: Tab comes here, ← and → choose.
Item {
    id: root
    property var values: []
    property var value
    property string label               // for a screen reader; SRow fills it in
    property alias spacing: row.spacing
    default property alias content: row.data
    signal picked(var v)
    implicitWidth: row.implicitWidth; implicitHeight: row.implicitHeight
    activeFocusOnTab: true
    Keys.onPressed: ev => {
        const i = values.indexOf(value) + (ev.key === Qt.Key_Right ? 1 : ev.key === Qt.Key_Left ? -1 : NaN)
        if (isNaN(i)) return
        if (i >= 0 && i < values.length) picked(values[i])
        ev.accepted = true
    }
    Accessible.role: Accessible.Grouping
    Accessible.name: label
    FocusRing { radius: 10; gap: 4 }
    Row { id: row }
}
