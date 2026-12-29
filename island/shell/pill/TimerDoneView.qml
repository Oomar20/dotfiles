import QtQuick
import qs
import qs.components
import qs.services

Row {
    property bool hovered
    readonly property color tint: Qt.rgba(Theme.timer.r, Theme.timer.g, Theme.timer.b, 0.35)
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: 0xf253 // hourglass-end
        color: Theme.timer
        SequentialAnimation on scale {
            loops: Animation.Infinite
            NumberAnimation { to: 1.25; duration: 350; easing.type: Easing.OutQuad }
            NumberAnimation { to: 1; duration: 350; easing.type: Easing.InQuad }
        }
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: "Time's up"
        strong: true
    }
    IconButton {
        anchors.verticalCenter: parent.verticalCenter
        code: 0xf00c // check
        onClicked: Countdown.dismiss()
    }
}
