// What's playing, between the day and the to-dos in the home panel. Only
// there when something is.
import Quickshell.Widgets
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: root
    height: 48

    // live streams report no length, or an absurd one
    readonly property bool live: Media.length > 86400

    function fmt(s: real): string {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    ClippingRectangle {
        id: art
        width: 48
        height: 48
        radius: 10
        color: Theme.surface
        Image {
            anchors.fill: parent
            source: Media.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(96, 96)
        }
        Icon { anchors.centerIn: parent; visible: Media.artUrl === ""; code: 0xf001; size: 16; color: Theme.textDim }
    }

    Column {
        anchors.left: art.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: root.live || Media.length <= 0 ? root.width - 60 - buttons.width - 20 : 220
        spacing: 2
        Label { width: parent.width; text: Media.title; textFormat: Text.PlainText; strong: true; elide: Text.ElideRight }
        Label { width: parent.width; text: Media.artist || Media.appName; textFormat: Text.PlainText; dim: true; elide: Text.ElideRight; font.pixelSize: 12 }
    }

    // scrubber
    Item {
        anchors.left: art.right
        anchors.leftMargin: 252
        anchors.right: buttons.left
        anchors.rightMargin: 20
        height: parent.height
        visible: Media.length > 0 && !root.live
        readonly property real frac: Media.length > 0 ? Math.min(1, (scrub.pressed ? scrub.preview : Media.position) / Media.length) : 0

        Label {
            id: at
            anchors.verticalCenter: parent.verticalCenter
            text: root.fmt(scrub.pressed ? scrub.preview : Media.position)
            dim: true
            tabular: true
            font.pixelSize: Theme.fontSmall
        }
        Label {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.fmt(Media.length)
            dim: true
            tabular: true
            font.pixelSize: Theme.fontSmall
        }
        Rectangle {
            id: track
            anchors.left: at.right
            anchors.leftMargin: 10
            anchors.right: total.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16)
            Rectangle { width: parent.width * track.parent.frac; height: parent.height; radius: 2; color: Theme.primary }
            Rectangle {
                visible: Media.canSeek && (scrub.containsMouse || scrub.pressed)
                x: track.width * track.parent.frac - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                radius: 6
                color: Theme.text
            }
            MouseArea {
                id: scrub
                property real preview: 0
                function at(mouse: var): real { return Math.max(0, Math.min(1, mouse.x / track.width)) * Media.length; }
                width: parent.width
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                enabled: Media.canSeek
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => preview = at(mouse)
                onPositionChanged: mouse => { if (pressed) preview = at(mouse); }
                onReleased: Media.seek(preview)
            }
        }
    }

    Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        IconButton { code: 0xf048; size: 13; implicitWidth: 34; implicitHeight: 34; onClicked: Media.previous() }
        IconButton { code: Media.playing ? 0xf04c : 0xf04b; size: 17; implicitWidth: 34; implicitHeight: 34; onClicked: Media.toggle() }
        IconButton { code: 0xf051; size: 13; implicitWidth: 34; implicitHeight: 34; onClicked: Media.next() }
    }
}
