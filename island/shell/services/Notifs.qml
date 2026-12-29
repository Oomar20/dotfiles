// Every notification goes through here: apps (D-Bus), login codes, and
// Island's own alerts (post()). Each one gets a route from what you're doing
// (Focus) and your settings, then shows in the pill one at a time.
// See docs/notifications.md.
//
// The D-Bus server only runs where Island owns org.freedesktop.Notifications:
// a real Island login, or `island-nested --private-bus` for testing.
// History lives in memory only, so codes are never written to disk.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import qs

Singleton {
    id: root

    readonly property bool serving: Quickshell.env("ISLAND_NESTED") !== "1" || Quickshell.env("ISLAND_NOTIFY") === "1"

    // newest first. An entry:
    // { key, n, app, appId, icon, image, glyph, accent, summary, body, time,
    //   urgency: "low"|"normal"|"critical", important, kind: "message"|"toast"|"summary",
    //   code, count, progress (-1 or 0..1), actions: [{id, text}], run }
    property var history: []
    readonly property int count: history.length
    property var latest: null           // shown in the pill right now
    property var recent: null           // the last one shown, kept while the pill fades out
    property var queue: []              // waiting their turn
    readonly property int waiting: queue.length
    property var held: []               // kept back while you were busy, for the summary
    property var code: null             // { code, app, time, copied }
    property bool hold: false           // pill is hovered: keep the message up
    // messages show as a large card, toasts as one line. Not reset when a
    // message ends: the card leaves as a card
    property bool expanded: false
    signal presented()
    readonly property int codeLifeMs: 120000

    // what decides the route (see the table in docs/notifications.md)
    readonly property string context: Focus.locked ? "locked"
        : Focus.mode === "game" ? "game"
        : Focus.mode === "fullscreen" ? "fullscreen"
        : Focus.away ? "away"
        : Settings.dnd ? "dnd" : "normal"
    readonly property bool busy: context !== "normal"

    // asks the bar on the focused screen to open the history panel
    signal centerRequested()

    // ---- routing: "pop" | "hold" (history + summary later) | "quiet" (history only)
    function route(e: var): string {
        if (e.urgency === "low")
            return "quiet";
        const ctx = context;
        if (e.kind === "toast")
            return ctx === "normal" || ctx === "dnd" ? "pop" : "quiet";
        // from the app you're looking at: it's already in front of you
        if (!Settings.notifyFocusedApp && !e.important && (ctx === "normal" || ctx === "fullscreen") && Focus.isFront(e.app, e.appId))
            return "quiet";
        switch (ctx) {
        case "locked":
            return "hold";
        case "away":
            return e.important ? "pop" : "hold";
        case "dnd":
            return e.important ? "pop" : "hold";
        case "fullscreen": {
            const s = Settings.notifyFullscreen;
            return s === "all" || (s === "important" && e.important) ? "pop" : "hold";
        }
        case "game":
            return Settings.notifyGame === "important" && e.important ? "pop" : "hold";
        }
        return "pop";
    }

    // calls, alarms, critical ones and codes get through games and DND
    function isImportant(n: var, codeText: string): bool {
        if (codeText || n.urgency === NotificationUrgency.Critical)
            return true;
        const cat = String((n.hints || {})["category"] || "");
        return /^(call|x-.*call|im\.call)/i.test(cat) || /\b(incoming call|is calling|calling you|gelen arama|arıyor)\b/i.test((n.summary || "") + " " + (n.body || ""));
    }

    // ---- Island's own alerts
    // spec: { app, icon, glyph, accent, summary, body, urgency, important, kind,
    //         run, keep (history; default: messages yes, toasts no), popup (default true) }
    function post(spec: var): void {
        const e = Object.assign({
            key: "island:" + Date.now() + ":" + Math.random().toString(36).slice(2, 6),
            n: null, app: "Island", appId: "", icon: "", image: "", glyph: 0, accent: "",
            summary: "", body: "", time: Date.now(), urgency: "normal", important: false,
            kind: "message", code: "", count: 1, progress: -1, actions: [], run: null
        }, spec);
        if (e.urgency === "critical")
            e.important = true;
        if (!e.glyph && !e.image && _glyphFor(e.icon)) {
            e.glyph = _glyphFor(e.icon)[0];
            e.accent = e.accent || _glyphFor(e.icon)[1];
        }
        // window alerts send the window's app id as the icon
        if (!e.glyph && !e.image)
            e.icon = _appIcon(e.icon, e.appId);
        const keep = spec.keep !== undefined ? spec.keep : e.kind === "message";
        if (keep)
            history = [e].concat(history).slice(0, 100);
        if (spec.popup === false)
            return;
        _route(e);
    }

    // ---- actions
    function dismiss(entry: var): void {
        if (entry.n)
            entry.n.dismiss();
        _remove(entry.key);
    }
    function clearAll(): void {
        for (const e of history)
            if (e.n)
                e.n.dismiss();
        history = [];
        held = [];
        queue = [];
        if (latest)
            dismissLatest();
    }
    function activate(entry: var): void {
        if (entry.run) {
            entry.run();
        } else if (entry.n) {
            const acts = entry.n.actions;
            const a = acts.find(x => x.identifier === "default") ?? acts[0];
            if (a)
                a.invoke();
            focusApp(entry);
        }
        if (entry.n)
            dismiss(entry);
        else if (latest && latest.key === entry.key)
            dismissLatest();
    }
    function invokeAction(entry: var, id: string): void {
        if (!entry.n)
            return;
        const a = entry.n.actions.find(x => x.identifier === id);
        if (a)
            a.invoke();
        dismiss(entry);
    }
    // brings the app's window forward (most apps don't raise themselves)
    function focusApp(entry: var): void {
        const want = [entry.appId, entry.app].map(Focus.norm).filter(s => s);
        if (!want.length)
            return;
        const t = ToplevelManager.toplevels.values.find(w => {
            const id = Focus.norm(w.appId);
            return id && want.some(x => x === id || (x.length > 3 && (id.startsWith(x) || x.startsWith(id))));
        });
        if (t)
            t.activate();
    }
    function dismissLatest(): void {
        if (!latest)
            return;
        latest = null;
        messageTimer.stop();
        gap.restart();
    }
    function copyCode(): void {
        if (!code)
            return;
        Quickshell.execDetached(["wl-copy", code.code]);
        code = Object.assign({}, code, { copied: true });
        codeTimer.interval = 1600;
        codeTimer.restart();
    }
    function dismissCode(): void {
        code = null;
    }
    function toggleDnd(): void {
        Settings.dnd = !Settings.dnd;
    }

    // ---- code detection: needs a code-ish word and a 4–8 digit number
    function extractCode(text: string): string {
        const t = text.replace(/\s+/g, " ");
        if (!/(code|kod|otp|passcode|pin\b|verif|doğrula|dogrula|şifre|sifre|2fa|two-factor|one-time|tek kullanımlık|giriş|sign[- ]?in|log[- ]?in)/i.test(t))
            return "";
        // a 4–8 digit run (or "123 456"), not part of a longer number, decimal, time or date
        // dashed dates (2026-12-23, 23-12-2026) go first: a dash alone can precede a real code (G-482913)
        const undated = t.replace(/\b\d{4}-\d{1,2}-\d{1,2}(?!\d)|\b\d{1,2}-\d{1,2}-\d{4}\b/g, " ");
        const m = undated.match(/(^|[^\d.,:\/])(\d{3}[ -]\d{3}|\d{4,8})(?![\d]|[.,:\/]\d)/);
        return m ? m[2].replace(/[ -]/g, "") : "";
    }

    // ---- samples for testing (`islandctl notify <kind>`)
    function test(kind: string): string {
        const app = { app: "Discord", appId: "discord", icon: "discord" };
        const one = (extra) => post(Object.assign({}, app, { summary: "Mira", body: "are we still on for tonight?" }, extra));
        switch (kind) {
        case "message": one({}); break;
        case "burst":
            one({ summary: "Mira", body: "hey" });
            one({ summary: "Mira", body: "you there?" });
            one({ summary: "Mira", body: "call me when you can" });
            break;
        case "queue":
            one({});
            post({ app: "Mail", icon: "mail-message-new", summary: "Invoice #2041", body: "Your receipt from the hosting provider" });
            post({ app: "Firefox", icon: "firefox", summary: "github.com", body: "Review requested on island#12" });
            break;
        case "critical": post({ glyph: 0xf071, urgency: "critical", summary: "Disk almost full", body: "2 GB left on /home" }); break;
        case "call": one({ important: true, summary: "Incoming call", body: "Mira is calling you" }); break;
        case "code": post({ app: "Google", icon: "google", summary: "Verification code", body: "Your Google verification code is 482913", code: "482913", important: true }); break;
        case "progress":
            post({ app: "Files", icon: "org.gnome.Nautilus", summary: "Copying 3 files", body: "to Downloads", progress: 0.42 });
            break;
        case "toast": post({ kind: "toast", glyph: 0xf0e7, accent: Theme.primary, summary: "Charging", body: "81%" }); break;
        case "low": one({ urgency: "low", summary: "Low", body: "only in the history" }); break;
        case "island": post({ glyph: 0xf0f3, accent: Theme.timer, summary: "Time's up", body: "Tea (4 min)" }); break;
        default: return "kinds: message burst queue critical call code progress toast low island";
        }
        return "sent " + kind + " (" + context + ")";
    }

    // ---- internals
    function _remove(key: string): void {
        history = history.filter(e => e.key !== key);
        queue = queue.filter(e => e.key !== key);
        held = held.filter(e => e.key !== key);
        if (latest && latest.key === key)
            dismissLatest();
    }

    // Generic status icons scripts send (notify-send -i dialog-warning) are
    // shown as Island's own glyphs: Qt fails to load several of them from
    // the theme, and they read better in the island's style anyway.
    function _glyphFor(icon: string): var {
        const i = String(icon || "").toLowerCase().replace(/-symbolic$/, "");
        const map = {
            "dialog-warning": [0xf071, Theme.timer], "dialog-error": [0xf057, Theme.danger],
            "dialog-information": [0xf05a, Theme.primary], "dialog-question": [0xf059, Theme.primary],
            "dialog-password": [0xf084, Theme.primary], "security-high": [0xf3ed, Theme.primary],
            "emblem-ok": [0xf058, Theme.primary], "emblem-important": [0xf06a, Theme.timer],
            "alarm": [0xf0f3, Theme.timer], "appointment-soon": [0xf133, Theme.tertiary],
            "battery-low": [0xf243, Theme.danger], "battery-caution": [0xf244, Theme.danger],
            "network-wireless": [0xf1eb, Theme.primary], "audio-volume-high": [0xf028, Theme.primary],
            "mail-message-new": [0xf0e0, Theme.primary], "mail-unread": [0xf0e0, Theme.primary],
            "software-update-available": [0xf019, Theme.primary], "system-software-update": [0xf019, Theme.primary]
        };
        return map[i] ?? (/^dialog-/.test(i) ? [0xf05a, Theme.primary] : null);
    }

    // notify-send -i <name> arrives as image "image://icon/<name>"
    function _iconName(n: var): string {
        const img = String(n.image || "");
        if (img.startsWith("image://icon/"))
            return img.slice(13).split("?")[0];
        return img ? "" : String(n.appIcon || "");
    }

    // The app's icon. Many apps send only their desktop id, which isn't always
    // an icon name (com.anthropic.Claude's icon is "claude-desktop").
    function _appIcon(icon: string, appId: string): string {
        const entry = Focus.entryFor(appId);
        const names = [icon, entry ? entry.icon : "", appId].map(s => String(s || "")).filter(s => s);
        return names.find(s => s.startsWith("/") || s.includes("://") || Quickshell.iconPath(s, true) !== "") ?? names[0] ?? "";
    }

    function _progress(n: var): real {
        const v = (n.hints || {})["value"];
        return v === undefined || v === null || isNaN(Number(v)) ? -1 : Math.max(0, Math.min(1, Number(v) / 100));
    }

    function _add(n: var): void {
        n.tracked = true;
        const found = n.lastGeneration ? null : history.find(e => e.n === n);
        let urg = n.urgency === NotificationUrgency.Critical ? "critical" : n.urgency === NotificationUrgency.Low ? "low" : "normal";
        // some apps send everything as low priority; these count as normal
        if (urg === "low" && (Settings.notifyLowFrom || []).some(a => {
            const x = Focus.norm(a);
            return x && (Focus.norm(n.appName) === x || Focus.norm(n.desktopEntry) === x);
        }))
            urg = "normal";
        const codeText = extractCode((n.summary || "") + " " + (n.body || ""));
        const entry = {
            key: found ? found.key : n.id + ":" + Date.now(),
            n: n,
            app: n.appName || "",
            appId: n.desktopEntry || "",
            icon: _appIcon(n.appIcon || "", n.desktopEntry || ""),
            image: n.image || "",
            glyph: _glyphFor(_iconName(n))?.[0] ?? 0,
            accent: _glyphFor(_iconName(n))?.[1] ?? "",
            summary: n.summary || "",
            body: n.body || "",
            time: Date.now(),
            urgency: urg,
            important: isImportant(n, codeText),
            kind: "message",
            code: codeText,
            count: 1,
            progress: _progress(n),
            actions: (n.actions || []).filter(a => a.identifier !== "default" && a.text).slice(0, 2).map(a => ({ id: a.identifier, text: a.text })),
            run: null
        };
        if (!found)
            n.closed.connect(() => root._remove(entry.key));

        if (!n.transient)
            history = [entry].concat(history.filter(e => e.key !== entry.key)).slice(0, 100);

        // kept across a shell reload: back into the history, but don't pop up again
        if (n.lastGeneration)
            return;

        // an update to one that's on screen or waiting: change it in place
        if (found) {
            if (latest && latest.key === entry.key) {
                latest = Object.assign({}, entry, { count: latest.count });
                recent = latest;
                return;
            }
            const i = queue.findIndex(e => e.key === entry.key);
            if (i >= 0) {
                const q = queue.slice();
                q[i] = entry;
                queue = q;
                return;
            }
            // progress updates of something already seen don't pop again
            if (entry.progress >= 0)
                return;
        }
        _route(entry);
    }

    function _route(e: var): void {
        const r = route(e);
        // which way each one went, without its text (codes stay out of logs)
        if (e.kind !== "toast")
            console.info("notification:", Qt.formatTime(new Date(), "hh:mm:ss"), JSON.stringify(e.app || "?"), e.appId ? "(" + e.appId + ")" : "", e.urgency, "->", r, "in", context, Focus.isFront(e.app, e.appId) ? "(from the app in front)" : "");
        if (r === "hold") {
            held = held.concat([e]);
            return;
        }
        if (r === "quiet")
            return;
        if (e.code) {
            code = { code: e.code, app: e.app, time: Date.now(), copied: false };
            codeTimer.interval = codeLifeMs;
            codeTimer.restart();
            return;
        }
        _show(e);
    }

    function _sameBurst(a: var, b: var): bool {
        return !!a && !!b && a.kind === "message" && b.kind === "message" && a.app !== "" && a.app === b.app
            && a.app !== "Island" && !a.important && !b.important && a.progress < 0 && b.progress < 0
            && b.time - a.time < 12000;
    }

    function _show(e: var): void {
        // a burst from the same app merges into one
        if (_sameBurst(latest, e)) {
            latest = Object.assign({}, e, { count: latest.count + 1 });
            recent = latest;
            _present(latest);
            return;
        }
        const j = queue.findIndex(q => _sameBurst(q, e));
        if (j >= 0) {
            const q = queue.slice();
            q[j] = Object.assign({}, e, { count: q[j].count + 1 });
            queue = q;
            return;
        }
        if (!latest && !gap.running) {
            _present(e);
            return;
        }
        // important ones go to the front
        queue = e.important ? [e].concat(queue) : queue.concat([e]);
        // others waiting: the current one makes room sooner
        if (latest && !latest.important && latest.kind !== "toast") {
            const left = _deadline - Date.now();
            if (left > 2500) {
                messageTimer.interval = 2500;
                messageTimer.restart();
                _deadline = Date.now() + 2500;
            }
        }
    }

    property real _deadline: 0
    function _duration(e: var): int {
        const full = Focus.mode !== "normal";      // on the overlay: shorter
        if (e.kind === "toast")
            return 2600;
        if (e.urgency === "critical")
            return full ? 10000 : 20000;
        if (e.important)
            return 7000;
        return queue.length ? 4500 : 5000;
    }
    function _present(e: var): void {
        latest = e;
        recent = e;
        const d = _duration(e);
        _deadline = Date.now() + d;
        messageTimer.interval = d;
        messageTimer.restart();
        expanded = e.kind !== "toast";
        if (expanded)
            presented();
    }
    function _next(): void {
        if (latest || !queue.length)
            return;
        const e = queue[0];
        queue = queue.slice(1);
        // came in a while ago and no longer allowed (you started a game
        // meanwhile): it goes to the summary instead
        if (route(e) === "hold") {
            held = held.concat([e]);
            _next();
            return;
        }
        _present(e);
    }

    // ---- the summary when you're back
    property string _busyAs: "normal"
    readonly property var reasons: ({
        game: "While you were playing",
        fullscreen: "While you were watching",
        dnd: "While Do not disturb was on",
        locked: "While you were away",
        away: "While you were away"
    })
    onContextChanged: {
        if (context !== "normal") {
            if (_busyAs === "normal" || context === "locked" || context === "game")
                _busyAs = context;
            // what's showing or waiting and is no longer allowed waits for the summary
            const keep = [], back = [];
            for (const e of queue)
                (route(e) === "hold" ? back : keep).push(e);
            if (latest && route(latest) === "hold")
                back.push(latest);
            if (back.length) {
                held = held.concat(back);
                queue = keep;
                if (latest && back.indexOf(latest) >= 0)
                    dismissLatest();
            }
            release.stop();
        } else {
            release.restart();
        }
    }
    // a short alt-tab out of a game doesn't count: wait a moment
    Timer {
        id: release
        interval: 1500
        onTriggered: {
            if (root.context !== "normal")
                return;
            const why = root.reasons[root._busyAs] || "While you were away";
            root._busyAs = "normal";
            // only what's still there (not dismissed meanwhile)
            const items = root.held.filter(e => !e.n || root.history.some(h => h.key === e.key));
            root.held = [];
            if (!items.length)
                return;
            // a login code that's still fresh gets its card back
            const c = items.filter(e => e.code && Date.now() - e.time < root.codeLifeMs).pop();
            if (c) {
                root.code = { code: c.code, app: c.app, time: c.time, copied: false };
                codeTimer.interval = Math.max(5000, root.codeLifeMs - (Date.now() - c.time));
                codeTimer.restart();
            }
            const others = items.filter(e => e !== c);
            if (!others.length)
                return;
            if (others.length === 1) {
                root._show(Object.assign({}, others[0], { time: Date.now() }));
                return;
            }
            const apps = [];
            for (const e of others)
                if (apps.indexOf(e.app || "Island") < 0)
                    apps.push(e.app || "Island");
            root._show({
                key: "summary:" + Date.now(), n: null, app: "", appId: "", icon: "", image: "",
                glyph: 0xf0f3, accent: "", summary: why,
                body: others.length + " notifications · " + apps.slice(0, 3).join(", ") + (apps.length > 3 ? " +" + (apps.length - 3) : ""),
                time: Date.now(), urgency: "normal", important: false, kind: "summary",
                code: "", count: 1, progress: -1, actions: [],
                run: () => root.centerRequested()
            });
        }
    }

    // ---- keeping the notification name
    // If something else got org.freedesktop.Notifications (mako, started by
    // D-Bus while the shell restarted), stop it and register again.
    property bool _serverOn: true
    property string owner: ""            // process that owns the name, for `islandctl focus`
    readonly property bool _real: root.serving && Quickshell.env("ISLAND_NESTED") !== "1"
    Process {
        id: ownerCheck
        command: ["busctl", "--user", "status", "org.freedesktop.Notifications"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/^Comm=(.*)$/m);
                root.owner = m ? m[1] : "";
                if (!root._real || !root.owner || root.owner === "qs" || root.owner === "quickshell")
                    return;
                console.warn("notifications: " + root.owner + " has the name, taking it back");
                Quickshell.execDetached(["sh", "-c", "systemctl --user stop mako.service 2>/dev/null; pkill -x mako; pkill -x dunst; pkill -x swaync; true"]);
                root._serverOn = false;
                reclaim.restart();
            }
        }
    }
    Timer {
        interval: 60000
        repeat: true
        triggeredOnStart: true
        running: root._real
        onTriggered: ownerCheck.running = true
    }
    Timer {
        id: reclaim
        interval: 800
        onTriggered: {
            root._serverOn = true;
            recheck.restart();
        }
    }
    Timer { id: recheck; interval: 1500; onTriggered: ownerCheck.running = true }

    LazyLoader {
        active: root.serving && root._serverOn

        NotificationServer {
            keepOnReload: true
            bodySupported: true
            actionsSupported: true
            imageSupported: true
            persistenceSupported: true
            onNotification: n => root._add(n)
        }
    }

    Timer {
        id: messageTimer
        onTriggered: {
            if (root.hold) {
                interval = 1500;
                restart();
            } else {
                root.dismissLatest();
            }
        }
    }
    // a breath between two messages, so the pill visibly changes
    Timer {
        id: gap
        interval: 320
        onTriggered: root._next()
    }
    Timer {
        id: codeTimer
        onTriggered: root.code = null
    }
}
