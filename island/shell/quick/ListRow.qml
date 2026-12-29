// One row in a quick-controls list (networks, devices, outputs).
import QtQuick
import qs
import qs.components

Rectangle {
    id: root
    property int icon
    property string text
    property string detail
    property bool checked: false
    property bool busy: false
    property int trailing: 0          // optional glyph on the right (lock, battery...)
    signal clicked()

    height: 38
    radius: 12
    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.08 : 0)

    Icon {
        id: ic
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        code: root.icon
        size: 12
        color: root.checked ? Theme.primary : Theme.textDim
    }
    Column {
        anchors.left: ic.right
        anchors.leftMargin: 12
        anchors.right: right.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        Label { width: parent.width; text: root.text; textFormat: Text.PlainText; strong: root.checked; elide: Text.ElideRight }
        Label { width: parent.width; visible: text !== ""; text: root.detail; textFormat: Text.PlainText; dim: true; elide: Text.ElideRight; font.pixelSize: Theme.fontSmall }
    }
    Row {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        Icon { anchors.verticalCenter: parent.verticalCenter; visible: root.trailing !== 0; code: root.trailing; size: 10; color: Theme.faint }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.checked || root.busy
            code: root.busy ? 0xf110 : 0xf00c
            size: 11
            color: Theme.primary
            RotationAnimation on rotation { running: root.busy; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
