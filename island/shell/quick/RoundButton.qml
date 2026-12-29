// Icon button with a label under it (Mic, Snip, Night, Output, Lock).
import QtQuick
import qs
import qs.components

Item {
    id: root
    property int icon
    property string label
    property bool on: false
    property color onColor: Theme.primary
    signal clicked()

    height: 64

    Rectangle {
        id: circle
        anchors.horizontalCenter: parent.horizontalCenter
        width: 44
        height: 44
        radius: 22
        color: root.on ? root.onColor : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.12 : 0.07)
        Behavior on color { ColorAnimation { duration: 140 } }
        Icon {
            anchors.centerIn: parent
            code: root.icon
            size: 14
            color: root.on ? Theme.surface : Theme.text
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
    }
    Label {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: circle.bottom
        anchors.topMargin: 5
        text: root.label
        dim: true
        font.pixelSize: Theme.fontSmall
    }
}
