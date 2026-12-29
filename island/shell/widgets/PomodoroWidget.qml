// Pomodoro: the bar shows the phase and time left; the panel starts,
// skips and stops rounds. Runs on the pill's countdown.
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property color tint: Pomodoro.phase === "work" ? Theme.timer : Theme.tertiary
    panelWidth: 320

    Icon { anchors.verticalCenter: parent.verticalCenter; code: Pomodoro.active && Pomodoro.phase !== "work" ? 0xf0f4 : 0xf2f2; size: 12; color: Pomodoro.active ? w.tint : Theme.text } // mug / stopwatch
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: Pomodoro.active ? Countdown.fmt(Countdown.remaining) : "Focus"
        tabular: true
        color: Pomodoro.active ? w.tint : Theme.text
    }
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        visible: Pomodoro.active
        Repeater {
            model: 4
            Rectangle {
                required property int index
                width: 5
                height: 5
                radius: 2.5
                color: index < Pomodoro.round - (Pomodoro.phase === "work" ? 1 : 0) ? w.tint : Theme.faint
            }
        }
    }

    panel: Component {
        Column {
            spacing: 14
            width: parent ? parent.width : 280

            PanelTitle {
                icon: 0xf2f2
                title: "Pomodoro"
                accent: Theme.timer
                note: Pomodoro.active ? "Round " + Pomodoro.round + " of 4" : ""
            }
            Label {
                visible: Pomodoro.active
                text: (Pomodoro.phase === "work" ? "Focus" : Pomodoro.phase === "long" ? "Long break" : "Break") + " · " + Countdown.fmt(Countdown.remaining) + " left"
                font.pixelSize: 18
                strong: true
                tabular: true
                color: w.tint
            }
            Row {
                spacing: 8
                Repeater {
                    model: Pomodoro.presets
                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool on: Pomodoro.active && Pomodoro.preset === index
                        width: 80
                        height: 44
                        radius: 12
                        color: on ? Qt.rgba(Theme.timer.r, Theme.timer.g, Theme.timer.b, 0.25) : pa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                        Column {
                            anchors.centerIn: parent
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[0] + " min"; strong: true }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[1] + " / " + modelData[2] + " break"; dim: true; font.pixelSize: 10 }
                        }
                        MouseArea { id: pa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Pomodoro.start(index) }
                    }
                }
            }
            Row {
                spacing: 8
                visible: Pomodoro.active
                Repeater {
                    model: [["Skip", 0xf051, () => Pomodoro.skip()], ["Stop", 0xf04d, () => Pomodoro.stop()]]
                    Rectangle {
                        required property var modelData
                        width: 124
                        height: 34
                        radius: 17
                        color: ba.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        Row {
                            anchors.centerIn: parent
                            spacing: 8
                            Icon { anchors.verticalCenter: parent.verticalCenter; code: modelData[1]; size: 10 }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: modelData[0] }
                        }
                        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData[2]() }
                    }
                }
            }
            Item {
                width: parent.width
                height: 24
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Hold notifications while focusing" }
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    height: 22
                    radius: 11
                    color: Settings.pomodoroHold ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        y: 3
                        x: Settings.pomodoroHold ? parent.width - width - 3 : 3
                        color: Settings.pomodoroHold ? Theme.islandBase : Theme.text
                        Behavior on x { NumberAnimation { duration: 150 } }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Settings.pomodoroHold = !Settings.pomodoroHold }
                }
            }
        }
    }
}
