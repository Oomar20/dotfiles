// Files dragged over the pill: "Drop 2 files in the stash", then a short
// confirmation once dropped.
import QtQuick
import qs
import qs.components
import qs.services

Row {
    property bool hovered
    property int count: 0
    property bool done: false
    readonly property color tint: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.2)
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: parent.done ? 0xf00c : 0xf019 // check / download
        color: Theme.primary
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        strong: true
        text: {
            const n = parent.count, files = n === 1 ? "1 file" : (n > 0 ? n + " files" : "files");
            return parent.done ? "Stashed " + files : "Drop " + files + " in the stash";
        }
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        dim: true
        text: parent.done ? Stash.count + " in the stash" : "Drag back out whenever you need it"
    }
}
