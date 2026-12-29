// The stash: a box you drop files in and drag them back out of.
import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Controls
import qs
import qs.components
import qs.services

Rectangle {
    id: root
    property bool receiving: false      // files are being dragged over the panel

    radius: 18
    color: receiving ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16) : Qt.rgba(0, 0, 0, 0.22)
    border.width: receiving ? 2 : 0
    border.color: Theme.primary
    Behavior on color { ColorAnimation { duration: 120 } }

    Label {
        x: 16
        y: 12
        height: 22
        text: "Stash"
        font.pixelSize: 15
        strong: true
    }
    Label {
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: 12
        height: 22
        visible: Stash.count > 0
        text: "Clear"
        dim: !clearArea.containsMouse
        font.pixelSize: 12
        MouseArea { id: clearArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Stash.clear() }
    }

    Label {
        visible: Stash.count === 0
        x: 16
        y: 42
        width: parent.width - 32
        wrapMode: Text.WordWrap
        lineHeight: 1.25
        text: root.receiving ? "Let go to keep them here" : "Drop files here or on the clock, then drag them out where you need them."
        dim: !root.receiving
    }

    GridView {
        id: grid
        x: 8
        y: 42
        width: parent.width - 16
        height: parent.height - y - 8
        cellWidth: Math.floor(width / 3)
        cellHeight: 90
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Stash.items
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: st
            required property var modelData
            readonly property bool picture: /\.(png|jpe?g|webp|gif|bmp)$/i.test(modelData.name)
            width: grid.cellWidth
            height: grid.cellHeight
            radius: 12
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, stHover.hovered ? 0.09 : 0)
            HoverHandler { id: stHover }

            // what gets dragged out
            Item {
                id: dragItem
                Drag.active: dragArea.drag.active
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.mimeData: ({ "text/uri-list": "file://" + st.modelData.path.split("/").map(encodeURIComponent).join("/") + "\r\n" })
            }

            ClippingRectangle {
                visible: st.picture && thumb.status === Image.Ready
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8
                width: 66
                height: 50
                radius: 8
                color: "transparent"
                Image {
                    id: thumb
                    anchors.fill: parent
                    source: st.picture ? "file://" + st.modelData.path.split("/").map(encodeURIComponent).join("/") : ""
                    sourceSize.width: 160
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            AppIcon {
                visible: !st.picture || thumb.status !== Image.Ready
                anchors.horizontalCenter: parent.horizontalCenter
                y: 11
                source: st.modelData.dir ? "folder" : Launcher._fileIcon(st.modelData.name)
                size: 44
                fallback: 0xf15b
            }
            Label {
                x: 6
                y: 64
                width: parent.width - 12
                horizontalAlignment: Text.AlignHCenter
                text: st.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                font.pixelSize: 12
            }
            MouseArea {
                id: dragArea
                anchors.fill: parent
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                drag.target: dragItem
                onClicked: Stash.open(st.modelData.path)
            }
            Rectangle {
                visible: stHover.hovered
                anchors.right: parent.right
                anchors.margins: 4
                anchors.top: parent.top
                width: 22
                height: 22
                radius: 11
                color: Theme.islandBase
                IconButton { anchors.fill: parent; code: 0xf00d; size: 9; onClicked: Stash.remove(st.modelData.path) }
            }
        }
    }
}
