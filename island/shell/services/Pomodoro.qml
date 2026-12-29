// Pomodoro on top of the countdown: work, short break, and a long break
// every fourth round. Work rounds can hold notifications (Do not disturb).
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    id: root

    readonly property var presets: [[25, 5, 15], [50, 10, 20], [15, 3, 10]]
    property int preset: 0
    property string phase: "idle"      // idle, work, break, long
    property int round: 1              // 1..4 within a set
    readonly property bool active: phase !== "idle"

    function start(p: int): void {
        preset = p;
        round = 1;
        _work();
    }
    function stop(): void {
        phase = "idle";
        Countdown.cancel();
    }
    function skip(): void {
        if (phase === "work") {
            _break();
        } else if (active) {
            round = round % 4 + 1;
            _work();
        }
    }

    function _work(): void {
        phase = "work";
        const m = presets[preset][0];
        if (Settings.pomodoroHold)
            Countdown.startFocus(m);
        else
            Countdown.start(m * 60, "Focus");
    }
    function _break(): void {
        const long = round % 4 === 0;
        phase = long ? "long" : "break";
        Countdown.start(presets[preset][long ? 2 : 1] * 60, long ? "Long break" : "Break");
    }

    // a phase ended (or was cancelled from the pill)
    Connections {
        target: Countdown
        function onDoneChanged() {
            if (!Countdown.done || !root.active)
                return;
            if (root.phase === "work") {
                root._break();
            } else {
                root.round = root.round % 4 + 1;
                root._work();
            }
        }
        function onRunningChanged() {
            // `done` is set right after `running` clears, so look a moment later
            Qt.callLater(() => {
                if (!Countdown.running && !Countdown.done && root.active)
                    root.phase = "idle";
            });
        }
    }
}
