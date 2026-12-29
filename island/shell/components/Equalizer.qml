// Little bouncing bars while something plays.
import QtQuick
import qs

Row {
    id: root
    property bool playing: false
    property color color: Theme.primary

    spacing: 2
    height: 12

    Repeater {
        model: [420, 300, 520, 360]
        delegate: Rectangle {
            required property int modelData
            anchors.bottom: parent.bottom
            width: 2.5
            radius: 1
            color: root.color
            height: 3

            SequentialAnimation on height {
                running: root.playing
                loops: Animation.Infinite
                NumberAnimation { to: 12; duration: modelData; easing.type: Easing.InOutSine }
                NumberAnimation { to: 4; duration: modelData * 0.8; easing.type: Easing.InOutSine }
            }
            Behavior on height {
                enabled: !root.playing
                NumberAnimation { duration: 200 }
            }
            Connections {
                target: root
                function onPlayingChanged() { if (!root.playing) height = 3; }
            }
        }
    }
}
