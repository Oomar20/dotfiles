// Running processes grouped by app, for the task manager panel. procs.py
// decides what belongs together (its rules are listed there), reads /proc every 2 s and runs only while a panel is watching.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property int watchers: 0         // open task manager panels
    property string sortBy: "cpu"    // cpu, mem or name
    // [{ key, id, name, title, detail, names, icon, cpu (0..1 of the machine), mem (bytes), can, roots, procs }];
    // procs: [{ key, pid, start, name, label, unit, cmd, cpu, mem, can }]. `can`: may be ended.
    property var apps: []
    property int total: 0
    readonly property bool ready: total > 0

    // what was asked to quit: key -> { at, pids }. Still there after
    // `patience` ms, it can be forced.
    property var asked: ({})
    readonly property int patience: 4000
    property real now: 0             // time of the last reading

    function phase(key: string): string {
        const a = asked[key];
        return !a ? "" : now - a.at < patience ? "ending" : "stuck";
    }

    // item: one of `apps` or its `procs`. The first time asks politely
    // (SIGTERM), once it's stuck it's killed (SIGKILL).
    function end(item: var): void {
        if (!item || !item.can || phase(item.key) === "ending")
            return;
        const force = phase(item.key) === "stuck";
        const all = item.procs ? item.procs.map(p => [p.pid, p.start]) : [[item.pid, item.start]];
        reader.write(JSON.stringify({ pids: force || !item.procs ? all : item.roots, force: force }) + "\n");
        now = Date.now();
        asked = Object.assign({}, asked, { [item.key]: { at: now, pids: all.map(p => p.join(":")) } });
    }

    function _read(line: string): void {
        let d;
        try {
            d = JSON.parse(line);
        } catch (e) {
            console.warn("procs: unreadable line:", e);
            return;
        }
        const alive = new Set();
        for (const a of d.apps) {
            a.key = "a:" + a.id;
            const e = _entry(a);
            a.title = e ? e.name : a.name;
            a.icon = e ? e.icon : "";
            for (const p of a.procs) {
                p.key = "p:" + p.pid + ":" + p.start;
                alive.add(p.pid + ":" + p.start);
            }
        }
        now = Date.now();
        const left = {};
        for (const k in asked)
            if (asked[k].pids.some(p => alive.has(p)))
                left[k] = asked[k];
        asked = left;
        total = d.total;
        apps = d.apps;
    }

    // the installed app a group belongs to, for its name and icon. Exact
    // matches only, so a helper never shows up as some other app.
    property var _entries: ({})
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root._entries = {}; }
    }
    function _entry(a: var): var {
        if (a.id in _entries)
            return _entries[a.id];
        const base = s => (s || "").split("/").pop().toLowerCase();
        const all = DesktopEntries.applications.values.filter(e => !e.noDisplay);
        const find = n => all.find(e => e.id.toLowerCase() === n || (e.startupClass || "").toLowerCase() === n)
            ?? all.find(e => base((e.command || [])[0]).replace(/\.appimage$/, "") === n && e.command.length <= 2);
        // `names`: the best one first
        let e = null;
        for (const n of a.names)
            if (e = find(n.toLowerCase()))
                break;
        return _entries[a.id] = e ? { name: e.name, icon: e.icon } : null;
    }

    Process {
        id: reader
        command: ["python3", "-I", Quickshell.shellPath("services/procs.py")]
        running: root.watchers > 0
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root._read(line) }
        stderr: SplitParser { onRead: line => console.warn("procs:", line) }
    }
}
