import QtQuick
import qs

Rectangle {
    property real value: 0
    property color fill: Theme.primary

    implicitWidth: 30
    implicitHeight: 4
    radius: 2
    color: Theme.faint

    Rectangle {
        height: parent.height
        radius: parent.radius
        width: parent.width * Math.max(0, Math.min(1, parent.value))
        color: parent.fill
        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    }
}
