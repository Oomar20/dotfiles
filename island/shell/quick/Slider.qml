// Chunky full-width slider with an icon and its value.
import QtQuick
import qs
import qs.components

Item {
    id: root
    property int icon
    property real value: 0          // 0..1
    property bool muted: false
    property color accent: Theme.primary
    signal moved(real v)
    signal iconClicked()

    height: 40
    readonly property real shown: area.pressed ? area.v : value

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
    }
    Rectangle {
        width: Math.max(height, parent.width * root.shown)
        height: parent.height
        radius: height / 2
        color: root.muted ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2) : root.accent
        Behavior on width { enabled: !area.pressed; NumberAnimation { duration: 120 } }
    }
    MouseArea {
        id: area
        property real v: 0
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function at(x: real): real { return Math.max(0, Math.min(1, x / width)); }
        onPressed: mouse => { v = at(mouse.x); root.moved(v); }
        onPositionChanged: mouse => { if (pressed) { v = at(mouse.x); root.moved(v); } }
        onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
    Icon {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        code: root.icon
        size: 13
        color: root.shown > 0.08 && !root.muted ? Theme.surface : Theme.text
        MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: root.iconClicked() }
    }
    Label {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(root.shown * 100) + "%"
        tabular: true
        strong: true
        color: root.shown > 0.93 && !root.muted ? Theme.surface : Theme.text
    }
}
