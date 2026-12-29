// One window in the switcher: live thumbnail (or a big icon for hidden
// windows), its number, title and app.
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs
import qs.components

Item {
    id: root
    property var win
    property int number: 1
    property bool selected: false
    property bool live: false
    property var toplevel: null
    readonly property bool hovered: hover.hovered

    signal picked()
    signal hoverAt(at: point)   // the mouse is over the card, in scene coordinates
    signal closeClicked()

    HoverHandler {
        id: hover
        onPointChanged: if (hovered) root.hoverAt(point.scenePosition)
    }
    TapHandler { onTapped: root.picked() }

    ClippingRectangle {
        id: thumbBox
        width: parent.width
        height: parent.height - 44
        radius: 14
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)

        ScreencopyView {
            id: thumb
            anchors.centerIn: parent
            visible: !root.win.hidden && hasContent
            captureSource: !root.win.hidden && root.live && root.toplevel ? root.toplevel.wayland : null
            live: root.live
            // fit the window's shape inside the box
            readonly property real ar: sourceSize.width > 0 ? sourceSize.width / sourceSize.height : 16 / 9
            width: Math.min(parent.width, parent.height * ar)
            height: Math.min(parent.height, parent.width / ar)
            constraintSize: Qt.size(parent.width * 1.5, parent.height * 1.5)
        }

        // hidden window, or no frame yet: the app icon, large
        Column {
            anchors.centerIn: parent
            visible: !thumb.visible
            spacing: 8
            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                source: root.win.icon
                size: 52
                fallback: 0xf2d2
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.win.hidden
                text: "hidden · " + root.win.workspace.replace(/^special:/, "")
                dim: true
                font.pixelSize: Theme.fontSmall
            }
        }

        // number badge
        Rectangle {
            visible: root.number <= 9
            x: 8
            y: 8
            width: 22
            height: 22
            radius: 7
            color: Qt.rgba(Theme.islandBase.r, Theme.islandBase.g, Theme.islandBase.b, 0.85)
            Label {
                anchors.centerIn: parent
                text: root.number
                strong: true
                tabular: true
                font.pixelSize: Theme.fontSmall
            }
        }

        // close
        Rectangle {
            visible: root.hovered || root.selected
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            width: 22
            height: 22
            radius: 11
            color: closeHover.hovered ? Theme.danger : Qt.rgba(Theme.islandBase.r, Theme.islandBase.g, Theme.islandBase.b, 0.85)
            Icon {
                anchors.centerIn: parent
                code: 0xf00d
                size: 10
                color: closeHover.hovered ? Theme.surface : Theme.text
            }
            HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.closeClicked() }
        }
    }

    Row {
        anchors.top: thumbBox.bottom
        anchors.topMargin: 8
        width: parent.width
        spacing: 8

        AppIcon {
            anchors.verticalCenter: parent.verticalCenter
            source: root.win.icon
            size: 22
            fallback: 0xf2d2
        }
        Column {
            width: parent.width - 30
            spacing: 0
            Label {
                width: parent.width
                text: root.win.title
                textFormat: Text.PlainText
                strong: root.selected
                elide: Text.ElideRight
                font.pixelSize: 13
            }
            Label {
                width: parent.width
                text: root.win.appName + (root.win.hidden ? " · hidden" : "")
                textFormat: Text.PlainText
                dim: true
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSmall
            }
        }
    }
}
