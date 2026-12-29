// A rounded bar island. Its width animates when its content changes size.
import QtQuick
import qs

Rectangle {
    id: root
    default property alias content: row.data
    property int padding: Theme.pad
    property alias spacing: row.spacing
    property bool clickable: false
    // keep the content still at the left while the width animates
    property bool growRight: false
    signal wheel(int dy)
    signal clicked()

    implicitHeight: Theme.barHeight
    implicitWidth: Math.ceil(row.implicitWidth) + padding * 2
    radius: height / 2
    color: Theme.island
    border.color: Theme.islandBorder
    border.width: 1
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: root.clickable ? Qt.LeftButton : Qt.NoButton
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onWheel: w => root.wheel(w.angleDelta.y)
        onClicked: root.clicked()
    }

    Row {
        id: row
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.growRight ? (width + root.padding * 2 - root.width) / 2 : 0
        spacing: 10
    }
}
