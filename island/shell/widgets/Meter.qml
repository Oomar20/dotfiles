// A labelled bar: "Session  ███░░  42%  resets 14:20".
import QtQuick
import qs
import qs.components

Column {
    id: root
    property string label
    property string value
    property string note
    property real fraction: 0
    property color accent: Theme.primary
    width: parent ? parent.width : 300
    spacing: 6

    Item {
        width: parent.width
        height: 16
        Label { text: root.label; anchors.verticalCenter: parent.verticalCenter }
        Label {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.value + (root.note ? "  ·  " + root.note : "")
            dim: true
            tabular: true
            font.pixelSize: Theme.fontSmall
        }
    }
    Rectangle {
        width: parent.width
        height: 6
        radius: 3
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        Rectangle {
            width: Math.max(height, parent.width * Math.min(1, root.fraction))
            height: parent.height
            radius: 3
            visible: root.fraction > 0
            color: root.fraction > 0.9 ? Theme.danger : root.accent
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }
}
