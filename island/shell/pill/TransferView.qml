// Files on their way in: from whom, how far; hover for ×.
import QtQuick
import qs
import qs.components
import qs.services

Row {
    id: v
    property bool hovered
    readonly property var t: Transfers.transfer ?? Transfers.lastTransfer
    readonly property real progress: Transfers.progress
    readonly property color progressColor: Theme.primary
    readonly property color tint: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.1)
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: 0xf019 // download
        color: Theme.primary
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), 200)
        elide: Text.ElideMiddle
        textFormat: Text.PlainText
        strong: true
        text: !v.t ? "" : v.t.count === 1 ? Transfers.baseName(v.t.names[0])
            : "File " + Math.min(v.t.done + 1, v.t.count) + " of " + v.t.count
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), 140)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        dim: true
        text: v.t ? "from " + v.t.sender : ""
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        // as wide as "100%", so the pill doesn't twitch
        width: 38
        horizontalAlignment: Text.AlignRight
        tabular: true
        text: Math.floor(Math.max(0, Transfers.transfer ? Transfers.progress : 1) * 100) + "%"
    }
    IconButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: v.hovered
        code: 0xf00d // xmark
        onClicked: Transfers.cancel()
    }
}
