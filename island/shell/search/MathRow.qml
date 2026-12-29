// The maths answer: a big number, the expression under it, Copy ↵.
import QtQuick
import qs
import qs.components

Item {
    id: root
    property var item
    property bool selected: false

    height: 88

    Column {
        x: 24
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 48 - copy.width
        spacing: 2

        Text {
            width: parent.width
            text: root.item.title
            textFormat: Text.PlainText
            color: Theme.timer
            font.family: Theme.font
            font.pixelSize: 34
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
        }
        Label {
            width: parent.width
            text: "= " + root.item.sub
            textFormat: Text.PlainText
            dim: true
            elide: Text.ElideRight
        }
    }

    Rectangle {
        id: copy
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.verticalCenter: parent.verticalCenter
        width: copyRow.implicitWidth + 18
        height: 28
        radius: 9
        color: Qt.rgba(Theme.timer.r, Theme.timer.g, Theme.timer.b, root.selected ? 0.22 : 0.1)
        Row {
            id: copyRow
            anchors.centerIn: parent
            spacing: 6
            Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf0c5; size: 11; color: Theme.timer }
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Copy  ↵"; strong: true; color: Theme.timer; font.pixelSize: Theme.fontSmall }
        }
    }
}
