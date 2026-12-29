// To-dos and local events, kept in ~/.local/state/island/agenda.json.
// Quick-add reads plain text: "Dentist 3pm" or "Gym fri 7am" becomes an
// event, anything without a time a to-do, worded as typed. With Google Calendar signed in (islandd), its events show next
// to the local ones and quick-added events go to Google.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs

Singleton {
    id: root

    // [{ id, title, start (ms), end (ms), allDay?, source: "local"|"google", link?, meet?, color? }]
    readonly property var events: adapter.events.map(e => Object.assign({ source: "local" }, e)).concat(Daemon.calendarEvents)
    readonly property var todos: adapter.todos        // [{ id, text, created (ms) }]

    // ---------- days ----------

    function dayStart(t: real): real {
        const d = new Date(t);
        d.setHours(0, 0, 0, 0);
        return d.getTime();
    }
    function eventsOn(day: real): var {
        const a = dayStart(day), b = a + 86400000;
        return events.filter(e => e.allDay ? (e.start < b && e.end > a) : (e.start >= a && e.start < b))
            .sort((x, y) => (!!y.allDay - !!x.allDay) || (x.start - y.start));
    }
    // events still to come today, then later days
    function upcoming(limit: int): var {
        const now = Date.now();
        return events.filter(e => (e.end || e.start + 3600000) > now).sort((x, y) => x.start - y.start).slice(0, limit);
    }
    readonly property var nextEvent: {
        const _ = events;   // re-evaluate on change
        const now = Date.now(), end = dayStart(now) + 86400000;
        return events.filter(e => !e.allDay && e.start > now && e.start < end).sort((x, y) => x.start - y.start)[0] ?? null;
    }

    // ---------- the pill's "upcoming event" ----------

    property var dismissed: []
    // an event starting within Settings.eventLeadMin, until 10 min after it began
    readonly property var soon: {
        const now = _tick >= 0 ? Date.now() : 0, lead = Settings.eventLeadMin * 60000;
        return events.filter(e => !e.allDay && e.start - now <= lead && e.start + 600000 > now && dismissed.indexOf(e.id) < 0)
            .sort((x, y) => x.start - y.start)[0] ?? null;
    }
    property int _tick: 0
    Timer { interval: 20000; repeat: true; running: true; onTriggered: root._tick++ }
    function dismissSoon(): void {
        if (soon)
            dismissed = dismissed.concat([soon.id]);
    }
    function openEvent(e: var): void {
        if (e && (e.meet || e.link))
            Quickshell.execDetached(["xdg-open", e.meet || e.link]);
    }

    // ---------- editing ----------

    function _id(): string {
        return Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    }
    function addTodo(text: string): void {
        adapter.todos = adapter.todos.concat([{ id: _id(), text: text, created: Date.now() }]);
    }
    // a finished to-do is gone at once; undoFinish() brings the last one back
    // for a few seconds
    property var finished: null
    Timer { id: finishedTimer; interval: 6000; onTriggered: root.finished = null }
    function finishTodo(id: string): void {
        finished = adapter.todos.find(t => t.id === id) ?? null;
        finishedTimer.restart();
        removeTodo(id);
    }
    function undoFinish(): void {
        if (finished)
            adapter.todos = adapter.todos.concat([finished]);
        finished = null;
    }
    function removeTodo(id: string): void {
        adapter.todos = adapter.todos.filter(t => t.id !== id);
    }
    function addEvent(title: string, start: real, end: real): void {
        adapter.events = adapter.events.concat([{ id: _id(), title: title, start: start, end: end || start + 3600000 }]);
    }
    function removeEvent(id: string): void {
        adapter.events = adapter.events.filter(e => e.id !== id);
    }

    // ---------- quick add ----------

    readonly property var _days: ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    // -> { kind: "event"|"todo", title, start }
    function parse(input: string): var {
        let text = " " + input.trim() + " ";
        const now = new Date();
        let day = null, hour = -1, minute = 0;

        const take = re => {
            const m = text.match(re);
            if (m)
                text = text.replace(m[0], " ");
            return m;
        };

        // time: "3pm", "3:30 pm", "15:00", "at 7"
        let m = take(/\s(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\s/i);
        if (m) {
            hour = parseInt(m[1]) % 12 + (m[3].toLowerCase() === "pm" ? 12 : 0);
            minute = m[2] ? parseInt(m[2]) : 0;
        } else if ((m = take(/\s(?:at\s+)?([01]?\d|2[0-3])[:.](\d{2})\s/))) {
            hour = parseInt(m[1]);
            minute = parseInt(m[2]);
        } else if ((m = take(/\sat\s+(\d{1,2})\s/i))) {
            hour = parseInt(m[1]);
            if (hour < 8)
                hour += 12;   // "at 7" means the evening
        } else if ((m = take(/\s(noon|midday)\s/i))) {
            hour = 12;
        }

        // day: today, tonight, tomorrow, weekday names, "in 3 days"
        if (take(/\s(today|tonight)\s/i)) {
            day = new Date(now);
        } else if (take(/\s(tomorrow|tmrw|tmr)\s/i)) {
            day = new Date(now);
            day.setDate(day.getDate() + 1);
        } else if ((m = take(/\sin\s+(\d+)\s+days?\s/i))) {
            day = new Date(now);
            day.setDate(day.getDate() + parseInt(m[1]));
        } else if ((m = take(/\s(?:on\s+|next\s+)?(sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat)[a-z]*\s/i))) {
            const want = _days.indexOf(m[1].slice(0, 3).toLowerCase());
            day = new Date(now);
            let diff = (want - now.getDay() + 7) % 7;
            // today's weekday means today if the time is still ahead, else next week
            if (diff === 0 && (hour < 0 || hour * 60 + minute <= now.getHours() * 60 + now.getMinutes()))
                diff = 7;
            day.setDate(day.getDate() + diff);
        }

        const tidy = s => {
            const title = s.replace(/\s+/g, " ").trim().replace(/^(?:remind me to|todo:?)\s+/i, "");
            return title.charAt(0).toUpperCase() + title.slice(1);
        };

        if (hour >= 0) {
            const d = day ?? new Date(now);
            d.setHours(hour, minute, 0, 0);
            // a time that already passed today, with no day given: tomorrow
            if (!day && d.getTime() < now.getTime() - 60000)
                d.setDate(d.getDate() + 1);
            return { kind: "event", title: tidy(text) || "Event", start: d.getTime() };
        }
        // no time: a to-do, with any day left in its words
        return { kind: "todo", title: tidy(input), start: 0 };
    }

    // adds it and returns a line for the toast
    function quickAdd(input: string): string {
        if (!input.trim())
            return "";
        const r = parse(input);
        if (!r.title)
            return "";
        if (r.kind === "event") {
            if (Daemon.calendarReady) {
                Daemon.send({ cmd: "calendar.add", title: r.title, start: r.start, end: r.start + 3600000 });
                return "Added to Google Calendar · " + r.title + " · " + Qt.formatDateTime(new Date(r.start), "ddd, MMM d, " + (Settings.clock24h ? "HH:mm" : "h:mm AP"));
            }
            addEvent(r.title, r.start, 0);
            return "Added to the calendar · " + r.title + " · " + Qt.formatDateTime(new Date(r.start), "ddd, MMM d, " + (Settings.clock24h ? "HH:mm" : "h:mm AP"));
        }
        addTodo(r.title);
        return "Added to to-dos · " + r.title;
    }

    // Written once after several changes: written after each, the file watcher
    // reloads an older version in between and loses some.
    function _save(): void { store.writeAdapter(); }

    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/island/agenda.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: Qt.callLater(root._save)
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }
        JsonAdapter {
            id: adapter
            property var events: []
            property var todos: []
        }
    }
}
