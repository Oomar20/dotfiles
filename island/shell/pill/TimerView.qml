import QtQuick
import qs
import qs.components
import qs.services

Row {
    property bool hovered
    readonly property color tint: Qt.rgba(Theme.timer.r, Theme.timer.g, Theme.timer.b, 0.22)
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: 0xf2f2 // stopwatch
        color: Theme.timer
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: Countdown.label
        strong: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: Countdown.fmt(Countdown.remaining)
        color: Theme.timer
        strong: true
        tabular: true
    }
    IconButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: parent.hovered
        code: 0xf00d // xmark
        onClicked: Countdown.cancel()
    }
}
