import QtQuick
import qs

Item {
    id: root
    property alias code: icon.code
    property alias size: icon.size
    property color color: Theme.text
    signal clicked()

    implicitWidth: 22
    implicitHeight: 22

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Theme.text
        opacity: area.containsMouse ? 0.12 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    Icon {
        id: icon
        anchors.centerIn: parent
        size: 11
        color: root.color
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
