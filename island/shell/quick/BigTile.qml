// Wi-Fi / Bluetooth tile: click toggles, › opens the list below.
import QtQuick
import qs
import qs.components

Rectangle {
    id: root
    property int icon
    property string title
    property string detail
    property bool on: false
    property bool expanded: false
    signal toggled()
    signal expand()

    height: 64
    radius: 18
    color: on ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.1 : 0.06)
    Behavior on color { ColorAnimation { duration: 140 } }
    readonly property color fg: on ? Theme.surface : Theme.text

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
    Icon {
        id: ic
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        code: root.icon
        size: 15
        color: root.fg
    }
    Column {
        anchors.left: ic.right
        anchors.leftMargin: 12
        anchors.right: more.left
        anchors.verticalCenter: parent.verticalCenter
        Label { width: parent.width; text: root.title; strong: true; color: root.fg; elide: Text.ElideRight }
        Label { width: parent.width; text: root.detail; textFormat: Text.PlainText; color: root.fg; opacity: 0.75; elide: Text.ElideRight; font.pixelSize: Theme.fontSmall }
    }
    Rectangle {
        id: more
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, moreArea.containsMouse ? 0.18 : 0.08)
        Icon {
            anchors.centerIn: parent
            code: 0xf054
            size: 10
            color: root.fg
            rotation: root.expanded ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: 160 } }
        }
        MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.expand() }
    }
}
