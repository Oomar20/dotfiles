// Base for bar widgets: a small island that shows a summary and opens its
// `panel` (a Component) below it when clicked.
import QtQuick
import qs
import qs.components

Island {
    id: root
    property Component panel: null
    // false while it has nothing to show (no data yet)
    property bool available: true
    property int panelWidth: 360
    // room its side of the bar has for widgets; shorten the summary when tight
    property real room: 1e6
    signal opened(Item widget)

    spacing: 8
    visible: available
    clickable: panel !== null
    onClicked: root.opened(root)
}
