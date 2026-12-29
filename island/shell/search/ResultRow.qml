// One search result: icon, title, subtitle, and a hint on the selected row.
import QtQuick
import qs
import qs.components

Item {
    id: root
    property var item
    property bool selected: false

    readonly property color accentColor: item.danger ? Theme.danger : item.accent ? Theme.timer : Theme.primary
    readonly property string kindLabel: ({ app: "App", file: item.dir ? "Folder" : "File", cmd: "Command", web: "Web" })[item.kind] || ""

    // icon: app/file icons by name, everything else a glyph in a tinted square
    Rectangle {
        id: iconBox
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 9
        color: root.item.icon ? "transparent" : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, root.item.accent || root.item.danger ? 0.2 : 0.12)

        AppIcon {
            anchors.centerIn: parent
            visible: !!root.item.icon
            source: root.item.icon || ""
            size: 28
            fallback: root.item.glyph || 0xf2d0
        }
        Icon {
            anchors.centerIn: parent
            visible: !root.item.icon
            code: root.item.glyph || 0xf0e7
            size: 13
            color: root.item.accent || root.item.danger ? root.accentColor : Theme.text
        }
    }

    Column {
        anchors.left: iconBox.right
        anchors.leftMargin: 14
        anchors.right: hint.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Label {
            width: parent.width
            text: root.item.title
            textFormat: Text.PlainText
            strong: true
            elide: Text.ElideRight
            font.pixelSize: 14
            color: root.item.danger ? Theme.danger : Theme.text
        }
        Label {
            width: parent.width
            visible: text !== ""
            text: root.item.sub || ""
            textFormat: Text.PlainText
            dim: true
            elide: Text.ElideMiddle
            font.pixelSize: Theme.fontSmall
        }
    }

    Row {
        id: hint
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.selected
            text: root.kindLabel
            color: Theme.faint
            font.pixelSize: Theme.fontSmall
        }
        Rectangle {
            visible: root.selected && !!root.item.hint
            anchors.verticalCenter: parent.verticalCenter
            width: hintText.implicitWidth + 14
            height: 22
            radius: 7
            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18)
            Label {
                id: hintText
                anchors.centerIn: parent
                text: (root.item.hint ? root.item.hint.charAt(0).toUpperCase() + root.item.hint.slice(1) : "") + "  ↵"
                color: root.accentColor
                strong: true
                font.pixelSize: Theme.fontSmall
            }
        }
    }
}
