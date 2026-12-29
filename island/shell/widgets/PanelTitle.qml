// Title line of a widget panel: icon, title, a dim note on the right.
import QtQuick
import qs
import qs.components

Item {
    id: root
    property int icon
    property bool brand: false
    property string title
    property string note
    property color accent: Theme.primary
    width: parent ? parent.width : 300
    implicitHeight: 28

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        Rectangle {
            width: 28
            height: 28
            radius: 9
            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.18)
            Icon { anchors.centerIn: parent; code: root.icon; brand: root.brand; size: 12; color: root.accent }
        }
        Label { anchors.verticalCenter: parent.verticalCenter; text: root.title; strong: true; font.pixelSize: 15 }
    }
    Label {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.note
        dim: true
        font.pixelSize: Theme.fontSmall
    }
}
