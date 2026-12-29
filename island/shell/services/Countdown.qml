// One countdown timer. Started from IPC (`islandctl timer 10m`) or search
// ("timer 10 min"). A focus session ("focus 25") is the same timer with Do
// Not Disturb on until it ends.
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    id: root

    property int total: 0
    property real endsAt: 0
    property int remaining: 0
    property bool running: false
    property bool done: false
    property string label: "Timer"
    property bool focus: false
    property bool _dndBefore: false
    readonly property real progress: total > 0 ? 1 - remaining / total : 0

    function start(seconds: int, name: string): void {
        _endFocus();
        total = seconds;
        endsAt = Date.now() + seconds * 1000;
        remaining = seconds;
        label = name || "Timer";
        done = false;
        running = true;
    }

    function startFocus(minutes: int): void {
        start(minutes * 60, "Focus");
        focus = true;
        _dndBefore = Settings.dnd;
        Settings.dnd = true;
    }

    function _endFocus(): void {
        if (!focus)
            return;
        focus = false;
        Settings.dnd = _dndBefore;
    }

    function cancel(): void {
        _endFocus();
        running = false;
        done = false;
    }

    function dismiss(): void {
        done = false;
    }

    // "10", "10m", "90s", "1h30m", "2 min" -> seconds; a bare number is minutes
    function parse(spec: string): int {
        const s = String(spec).trim().toLowerCase();
        if (/^\d+(\.\d+)?$/.test(s))
            return Math.round(parseFloat(s) * 60);
        let secs = 0, matched = false;
        const re = /(\d+(?:\.\d+)?)\s*(h|hr|hrs|hours?|m|mins?|minutes?|s|secs?|seconds?)\b/g;
        let m;
        while ((m = re.exec(s)) !== null) {
            matched = true;
            const n = parseFloat(m[1]);
            secs += m[2][0] === "h" ? n * 3600 : m[2][0] === "m" ? n * 60 : n;
        }
        return matched ? Math.round(secs) : 0;
    }

    function startSpec(spec: string): string {
        const s = parse(spec);
        if (s <= 0)
            return "could not read a duration from: " + spec;
        start(s, "Timer");
        return "timer set for " + fmt(s);
    }

    function fmt(s: int): string {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), sec = s % 60;
        const p = n => String(n).padStart(2, "0");
        return h > 0 ? h + ":" + p(m) + ":" + p(sec) : m + ":" + p(sec);
    }

    Timer {
        interval: 200
        repeat: true
        running: root.running
        onTriggered: {
            root.remaining = Math.max(0, Math.ceil((root.endsAt - Date.now()) / 1000));
            if (root.remaining === 0) {
                root.running = false;
                root._endFocus();
                root.done = true;
                autoDismiss.restart();
                // the pill shows "time's up" itself; this keeps it in the history
                Notifs.post({ glyph: 0xf0f3, accent: Theme.timer, important: true, popup: false,
                    summary: "Time's up", body: root.label + " (" + root.fmt(root.total) + ")" });
                if (Settings.timerSound)
                    Quickshell.execDetached(["pw-play", "--volume", String(Settings.timerVolume), Settings.timerSound]);
            }
        }
    }

    Timer {
        id: autoDismiss
        interval: 15000
        onTriggered: root.done = false
    }
}
