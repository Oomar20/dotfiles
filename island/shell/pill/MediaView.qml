// Cover + title + equalizer; hovering swaps the equalizer for controls.
import Quickshell.Widgets
import QtQuick
import qs
import qs.components
import qs.services

Row {
    id: v
    property bool hovered
    spacing: 10

    ClippingRectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 22
        radius: 6
        color: Theme.surface

        Image {
            anchors.fill: parent
            source: Media.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(64, 64)
        }
        Icon {
            anchors.centerIn: parent
            visible: Media.artUrl === ""
            code: 0xf001 // music
            size: 10
            color: Theme.textDim
        }
    }

    // the song title, or the current lyric line (hover shows the title)
    BarLabel {
        id: line
        readonly property bool lyric: Lyrics.active && !v.hovered
        anchors.verticalCenter: parent.verticalCenter
        width: lyric ? 320 : Math.min(Math.ceil(implicitWidth), 260)
        elide: Text.ElideRight
        text: lyric ? (Lyrics.line || "♪") : Media.title
        textFormat: Text.PlainText
        strong: !lyric
        onTextChanged: fadeIn.restart()
        NumberAnimation { id: fadeIn; target: line; property: "opacity"; from: 0.2; to: 1; duration: 260; easing.type: Easing.OutQuad }
    }

    Equalizer {
        anchors.verticalCenter: parent.verticalCenter
        visible: !v.hovered
        playing: Media.playing
        color: Theme.tertiary
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        visible: v.hovered
        spacing: 2

        IconButton { code: 0xf048; onClicked: Media.previous() }              // backward-step
        IconButton { code: Media.playing ? 0xf04c : 0xf04b; onClicked: Media.toggle() } // pause / play
        IconButton { code: 0xf051; onClicked: Media.next() }                  // forward-step
    }
}
