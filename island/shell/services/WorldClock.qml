// Times in other cities. Offsets come from the system's time zone data
// (TZ=... date), refreshed every 10 minutes so daylight saving is right.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs

Singleton {
    id: root

    property var offsets: ({})        // tz -> minutes east of UTC
    property var zones: []            // every tz id, for the picker
    readonly property var clocks: Settings.worldClocks

    function offsetOf(tz: string): int {
        return offsets[tz] ?? 0;
    }
    // a Date whose *local* fields show the time in tz
    function dateIn(tz: string, now: var): var {
        const utc = now.getTime() + now.getTimezoneOffset() * 60000;
        return new Date(utc + offsetOf(tz) * 60000);
    }
    // "3h ahead", "5h 30m behind", "same time"
    function relative(tz: string): string {
        const d = offsetOf(tz) + new Date().getTimezoneOffset();
        if (d === 0)
            return "same time";
        const a = Math.abs(d), h = Math.floor(a / 60), m = a % 60;
        return (h ? h + "h" : "") + (m ? (h ? " " : "") + m + "m" : "") + (d > 0 ? " ahead" : " behind");
    }
    function cityName(tz: string): string {
        return tz.split("/").pop().replace(/_/g, " ");
    }

    function add(tz: string): void {
        if (clocks.some(c => c.tz === tz))
            return;
        Settings.worldClocks = clocks.concat([{ name: cityName(tz), tz: tz }]);
        refresh();
    }
    function remove(tz: string): void {
        Settings.worldClocks = clocks.filter(c => c.tz !== tz);
    }
    function loadZones(): void {
        if (!zones.length)
            zoneProc.running = true;
    }

    function refresh(): void {
        offProc.running = false;
        offProc.command = ["sh", "-c", 'for z; do printf "%s %s\\n" "$z" "$(TZ="$z" date +%z)"; done', "sh"].concat(clocks.map(c => c.tz));
        offProc.running = true;
    }

    Process {
        id: offProc
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const l of text.split("\n")) {
                    const m = l.match(/^(\S+) ([+-])(\d\d)(\d\d)$/);
                    if (m)
                        o[m[1]] = (m[2] === "-" ? -1 : 1) * (parseInt(m[3]) * 60 + parseInt(m[4]));
                }
                root.offsets = o;
            }
        }
    }
    Process {
        id: zoneProc
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: root.zones = text.split("\n").filter(z => z.includes("/")) }
    }
    Timer {
        interval: 600000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Connections {
        target: Settings
        function onWorldClocksChanged() { root.refresh(); }
    }
}
