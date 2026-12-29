// A clickable list row: dot or icon, title, detail on the right.
import Quickshell
import QtQuick
import qs
import qs.components

Rectangle {
    id: root
    property string title
    property string sub
    property string detail
    property color dot: "transparent"
    property string url
    signal clicked()

    width: parent ? parent.width : 300
    height: sub ? 42 : 30
    radius: 10
    color: area.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"

    Rectangle {
        id: dotR
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 8
        height: 8
        radius: 4
        color: root.dot
        visible: root.dot.a > 0
    }
    Column {
        x: dotR.visible ? 24 : 8
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - detailL.width - 16
        Label { width: parent.width; text: root.title; elide: Text.ElideRight; textFormat: Text.PlainText }
        Label { width: parent.width; text: root.sub; visible: text !== ""; dim: true; elide: Text.ElideRight; font.pixelSize: Theme.fontSmall; textFormat: Text.PlainText }
    }
    Label {
        id: detailL
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.detail
        dim: true
        tabular: true
        font.pixelSize: Theme.fontSmall
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.url)
                Quickshell.execDetached(["xdg-open", root.url]);
            root.clicked();
        }
    }
}
