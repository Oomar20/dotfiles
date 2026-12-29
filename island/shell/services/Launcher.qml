// Search: turns a query into ranked results from several sources.
//   maths    qalc, shown as a big answer you can copy
//   commands "timer 10 min", "focus 25", lock, restart, switch profile...
//   apps     desktop entries, fuzzy matched, boosted by how often you open them
//   files    fd in your home folder (3+ characters)
//   web      "Search the web for ..." (always last)
// Results are plain objects; run() acts on one.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs

Singleton {
    id: root

    property string query: ""
    property var results: []
    property string confirmKey: ""   // a risky command waiting for a second Enter

    signal closeRequested()
    signal openRequested(string text)   // e.g. a home panel tile asking for "timer "

    readonly property string home: Quickshell.env("HOME")

    onQueryChanged: refresh()

    // re-run every source for the current query (also on each open, so
    // usage counts, Do not disturb and the timer state are current)
    function refresh(): void {
        confirmKey = "";
        _math = null;
        _files = [];
        _startMath();
        fileDelay.restart();
        _rebuild();
    }

    // ---------- scoring ----------

    // 0..100: how well `s` matches the lowercased query `q`
    function score(q: string, s: string): real {
        if (!s)
            return 0;
        s = s.toLowerCase();
        if (s === q)
            return 100;
        if (s.startsWith(q))
            return 92 - Math.min(10, (s.length - q.length) * 0.4);
        const i = s.indexOf(q);
        if (i > 0 && /[\s\-_.\/]/.test(s[i - 1]))
            return 78;
        const initials = s.split(/[\s\-_.]+/).filter(w => w).map(w => w[0]).join("");
        if (q.length >= 2 && initials.startsWith(q))
            return 72;
        if (i > 0)
            return 60;
        // letters in order, fewer gaps is better
        let j = 0, gaps = 0, last = -1;
        for (let k = 0; k < s.length && j < q.length; k++) {
            if (s[k] === q[j]) {
                if (last >= 0)
                    gaps += k - last - 1;
                last = k;
                j++;
            }
        }
        return j === q.length && q.length >= 3 ? Math.max(8, 40 - gaps * 3) : 0;
    }

    // only whole-word starts count (for descriptions and keywords)
    function wordScore(q: string, s: string): real {
        if (!s)
            return 0;
        let best = 0;
        for (const w of s.toLowerCase().split(/[\s;,\-_.]+/))
            if (w.startsWith(q))
                best = Math.max(best, w === q ? 90 : 80);
        return best;
    }

    // ---------- apps ----------

    function _apps(q: string): var {
        const entries = DesktopEntries.applications.values;
        const seen = {};
        const out = [];
        for (const e of entries) {
            if (!e || e.noDisplay || seen[e.id])
                continue;
            seen[e.id] = true;
            let s;
            if (q === "") {
                s = usage(e.id) > 0 ? 50 + usage(e.id) : (Settings.pinned.indexOf(e.id) >= 0 ? 40 - Settings.pinned.indexOf(e.id) : 0);
            } else {
                const kw = e.keywords && e.keywords.join ? e.keywords.join(";") : String(e.keywords || "");
                s = Math.max(score(q, e.name), wordScore(q, e.genericName) * 0.75, wordScore(q, kw) * 0.7, wordScore(q, e.id.replace(/^.*\./, "")) * 0.7);
                if (s > 0)
                    s += Math.min(14, usage(e.id) * 3);
            }
            if (s <= 0)
                continue;
            out.push({
                key: "app:" + e.id,
                kind: "app",
                title: e.name,
                sub: e.genericName || e.comment || "",
                icon: e.icon,
                glyph: 0xf2d0,
                hint: "open",
                score: s,
                id: e.id
            });
        }
        out.sort((a, b) => b.score - a.score || a.title.localeCompare(b.title));
        // drop the long tail once there is a good match
        const best = out.length ? out[0].score : 0;
        return out.filter(a => q === "" || a.score >= best * 0.5).slice(0, q === "" ? 8 : 6);
    }

    function launchEntry(id: string): void {
        const e = DesktopEntries.byId(id);
        if (!e)
            return;
        let cmd = Array.from(e.command);
        if (e.runInTerminal)
            cmd = ["kitty", "-e"].concat(cmd);
        // hypr-launch keeps slow apps on the workspace they were opened from
        Quickshell.execDetached({
            command: ["sh", "-c", 'command -v hypr-launch >/dev/null && exec hypr-launch "$@" || exec "$@"', "sh"].concat(cmd),
            workingDirectory: e.workingDirectory || root.home,
            environment: { PATH: root.home + "/.local/bin:" + Quickshell.env("PATH") }
        });
        _countLaunch(id);
    }

    // ---------- commands ----------

    // static commands: title, aliases, glyph, action, confirm?
    readonly property var commands: [
        { id: "lock", title: "Lock screen", words: "lock screen", glyph: 0xf023, sub: "Super+L" },
        { id: "suspend", title: "Suspend", words: "suspend sleep", glyph: 0xf186, sub: "Sleep now" },
        { id: "reboot", title: "Restart", words: "restart reboot", glyph: 0xf2f9, sub: "Restart the computer", confirm: true },
        { id: "poweroff", title: "Shut down", words: "shut down shutdown power off poweroff", glyph: 0xf011, sub: "Turn the computer off", confirm: true },
        { id: "logout", title: "Log out", words: "log out logout exit", glyph: 0xf2f5, sub: "Back to the login screen", confirm: true },
        { id: "switch", title: "Switch profile", words: "switch profile hyprland waybar old", glyph: 0xf362, sub: "Log out and pick Hyprland or Island at the login screen", confirm: true },
        { id: "dnd", title: "Do not disturb", words: "do not disturb dnd quiet silence", glyph: 0xf1f6, sub: "" },
        { id: "notifs", title: "Notifications", words: "notifications history", glyph: 0xf0f3, sub: "Open the history" },
        { id: "clear", title: "Clear notifications", words: "clear notifications dismiss", glyph: 0xf2ed, sub: "" },
        { id: "settings", title: "Island settings", words: "island settings preferences config", glyph: 0xf1de, sub: "~/.local/state/island/settings.json" },
        { id: "restart-shell", title: "Reload Island", words: "reload island restart shell", glyph: 0xf021, sub: "Restart the bar and panels" }
    ]

    function _commands(q: string): var {
        const out = [];
        // timer / focus take an argument
        let m = q.match(/^(?:timer|t)\s+(.+)$/) || q.match(/^(\d+(?:\.\d+)?\s*(?:h|hr|hours?|m|mins?|minutes?|s|secs?|seconds?)\b.*)$/);
        if (m) {
            const secs = Countdown.parse(m[1]);
            if (secs > 0)
                out.push({ key: "timer:" + secs, kind: "cmd", title: "Timer " + Countdown.fmt(secs), sub: "Shows in the pill", glyph: 0xf2f2, accent: true, hint: "start", score: 98, action: "timer", arg: secs });
        } else if (/^(timer|t)$/.test(q) || "timer".startsWith(q) && q.length >= 2) {
            out.push({ key: "timer:hint", kind: "cmd", title: "Timer…", sub: "Type a length, e.g. timer 10 min", glyph: 0xf2f2, hint: "", score: 80, action: "fill", arg: "timer " });
        }
        m = q.match(/^focus(?:\s+(\d+(?:\.\d+)?))?\s*(?:m|mins?|minutes?)?$/);
        if (m) {
            const min = m[1] ? parseFloat(m[1]) : 25;
            out.push({ key: "focus:" + min, kind: "cmd", title: "Focus for " + min + " min", sub: "Timer with Do not disturb until it ends", glyph: 0xf140, accent: true, hint: "start", score: 98, action: "focus", arg: min });
        } else if (q.length >= 2 && "focus".startsWith(q)) {
            out.push({ key: "focus:25", kind: "cmd", title: "Focus for 25 min", sub: "Type focus 50 for longer", glyph: 0xf140, hint: "start", score: 82, action: "focus", arg: 25 });
        }
        if (Countdown.running && q.length >= 2 && (score(q, "cancel timer") >= 60 || score(q, "stop timer") >= 60))
            out.push({ key: "timer:cancel", kind: "cmd", title: "Cancel " + Countdown.label.toLowerCase(), sub: Countdown.fmt(Countdown.remaining) + " left", glyph: 0xf00d, hint: "run", score: 90, action: "cancelTimer" });

        if (q.length >= 2) {
            for (const c of commands) {
                const s = Math.max(score(q, c.title), ...c.words.split(" ").map(w => score(q, w) * 0.95));
                if (s < 60)
                    continue;
                const waiting = root.confirmKey === "cmd:" + c.id;
                let sub = c.sub, title = c.title;
                if (c.id === "dnd")
                    title = Settings.dnd ? "Turn Do not disturb off" : "Turn Do not disturb on";
                out.push({
                    key: "cmd:" + c.id,
                    kind: "cmd",
                    title: title,
                    sub: waiting ? "Press Enter again to " + c.title.toLowerCase() : sub,
                    glyph: c.glyph,
                    danger: !!c.confirm && waiting,
                    hint: waiting ? "confirm" : "run",
                    score: s * 0.85,
                    action: c.id,
                    confirm: !!c.confirm
                });
            }
        }
        out.sort((a, b) => b.score - a.score);
        return out;
    }

    // ---------- maths (qalc) ----------

    property var _math: null
    property string _mathFor: ""

    function _mathInput(q: string): string {
        if (!/\d/.test(q))
            return "";
        if (!(/^[\d(.\-+√π]/.test(q) || /^(sqrt|cbrt|sin|cos|tan|log|ln|abs|round|floor|ceil|exp)\b/.test(q)))
            return "";
        let s = q.replace(/×/g, "*").replace(/÷/g, "/");
        // "18% of 240"  -> 18% * 240,  "15% off 80" -> 80 - 15%
        s = s.replace(/(\d+(?:\.\d+)?)\s*%\s*of\s+/g, "$1% * ");
        s = s.replace(/^(\d+(?:\.\d+)?)\s*%\s*off\s+(.+)$/, "($2) - $1%");
        // "100 eur in usd" -> to ("in" alone would read as inches)
        s = s.replace(/\s+in\s+([a-zA-Z$€£₺¥]+)\s*$/, " to $1");
        // whole units for conversions, not "3 mi + 188 yd"
        s = s.replace(/\s+to\s+([a-zA-Z$€£₺¥])/, " to -$1");
        return s;
    }

    function _startMath(): void {
        const input = _mathInput(query.trim());
        mathProc.running = false;
        if (!input)
            return;
        _mathFor = query;
        mathProc.command = ["qalc", "-t", "-set", "upxrates 1", "-set", "decimal comma 0", input];
        mathProc.running = true;
    }

    function _takeMath(out: string): void {
        if (_mathFor !== query)
            return;
        // drop padding zeros: "$116.9200000" -> "$116.92"
        const r = out.trim().split("\n").pop().trim().replace(/(\.\d*?[1-9])0+(?!\d)/g, "$1").replace(/\.0+(?!\d)/g, "");
        const plain = x => x.replace(/\s+/g, "").toLowerCase();
        if (!r || /error|warning|undefined/i.test(r) || plain(r) === plain(query) || plain(r) === plain(_mathInput(query.trim())) || /^[a-z]/i.test(r))
            return;
        _math = {
            key: "math",
            kind: "math",
            title: r,
            sub: query.trim(),
            glyph: 0xf1ec,
            hint: "copy"
        };
        _rebuild();
    }

    Process {
        id: mathProc
        stdout: StdioCollector {
            onStreamFinished: root._takeMath(text)
        }
    }

    // ---------- files (fd) ----------

    property var _files: []
    property string _filesFor: ""

    Timer {
        id: fileDelay
        interval: 140
        onTriggered: root._startFiles()
    }

    function _startFiles(): void {
        const q = query.trim();
        fileProc.running = false;
        if (q.length < 3 || /^(timer|t|focus)\b/.test(q.toLowerCase()) || _mathInput(q))
            return;
        _filesFor = query;
        let cmd = ["fd", "-i", "-F", "--max-results", "80", "--max-depth", "7"];
        for (const x of Settings.searchExclude)
            cmd.push("-E", x);
        fileProc.command = cmd.concat(["--", q, root.home]);
        fileProc.running = true;
    }

    function _takeFiles(out: string): void {
        if (_filesFor !== query)
            return;
        const q = query.trim().toLowerCase();
        const items = [];
        for (const line of out.split("\n")) {
            if (!line)
                continue;
            const dir = line.endsWith("/");
            const path = dir ? line.slice(0, -1) : line;
            const name = path.slice(path.lastIndexOf("/") + 1);
            const depth = path.split("/").length;
            const s = score(q, name) - depth * 4 + (dir ? 4 : 0);
            if (score(q, name) <= 0)
                continue;
            const parent = path.slice(0, path.lastIndexOf("/")).replace(root.home, "~");
            items.push({ key: "file:" + path, kind: "file", title: name, sub: parent, icon: dir ? "folder" : _fileIcon(name), glyph: dir ? 0xf07b : 0xf15b, hint: "open", score: s, path: path, dir: dir });
        }
        items.sort((a, b) => b.score - a.score);
        _files = items.slice(0, 5);
        _rebuild();
    }

    function _fileIcon(name: string): string {
        const ext = name.includes(".") ? name.slice(name.lastIndexOf(".") + 1).toLowerCase() : "";
        const map = {
            pdf: "application-pdf", png: "image-x-generic", jpg: "image-x-generic", jpeg: "image-x-generic", webp: "image-x-generic", gif: "image-x-generic", svg: "image-svg+xml",
            mp4: "video-x-generic", mkv: "video-x-generic", webm: "video-x-generic", mp3: "audio-x-generic", flac: "audio-x-generic", ogg: "audio-x-generic",
            zip: "package-x-generic", gz: "package-x-generic", xz: "package-x-generic", tar: "package-x-generic",
            md: "text-markdown", txt: "text-plain", json: "application-json", html: "text-html",
            py: "text-x-python", js: "text-x-javascript", ts: "text-x-script", qml: "text-x-qml", sh: "text-x-script", fish: "text-x-script",
            docx: "x-office-document", odt: "x-office-document", xlsx: "x-office-spreadsheet", ods: "x-office-spreadsheet", pptx: "x-office-presentation"
        };
        return map[ext] || "text-x-generic";
    }

    Process {
        id: fileProc
        stdout: StdioCollector {
            onStreamFinished: root._takeFiles(text)
        }
    }

    // ---------- web ----------

    function _web(q: string): var {
        const out = [];
        const t = q.trim();
        if (/^(https?:\/\/)?[\w-]+(\.[\w-]+)+(\/\S*)?$/i.test(t) && !/^\d+(\.\d+)*$/.test(t))
            out.push({ key: "url", kind: "web", title: "Open " + t.replace(/^https?:\/\//, ""), sub: "In your browser", glyph: 0xf0c1, hint: "open", url: /^https?:/.test(t) ? t : "https://" + t });
        out.push({ key: "web", kind: "web", title: "Search the web for “" + t + "”", sub: Settings.searchEngine.replace(/^https?:\/\/(www\.)?/, "").replace(/\/.*$/, ""), glyph: 0xf0ac, hint: "search", url: Settings.searchEngine.replace("%s", encodeURIComponent(t)) });
        return out;
    }

    // ---------- putting it together ----------

    function _rebuild(): void {
        const q = query.trim().toLowerCase();
        if (q === "") {
            results = _apps("");
            return;
        }
        const cmds = _commands(q);
        const strong = cmds.filter(c => c.score >= 80);
        const weak = cmds.filter(c => c.score < 80);
        let list = [];
        if (_math)
            list.push(_math);
        list = list.concat(strong, _apps(q), weak, _files, _web(query));
        results = list;
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { if (root.query === "") root._rebuild(); }
    }

    // ---------- running a result ----------

    // alt: Shift+Enter (open a file's folder)
    function run(item: var, alt: bool): void {
        if (!item)
            return;
        switch (item.kind) {
        case "math":
            Quickshell.execDetached(["wl-copy", "--", item.title]);
            break;
        case "app":
            launchEntry(item.id);
            break;
        case "file":
            if (alt && !item.dir)
                Quickshell.execDetached(["xdg-open", item.path.slice(0, item.path.lastIndexOf("/"))]);
            else
                Quickshell.execDetached(["xdg-open", item.path]);
            break;
        case "web":
            Quickshell.execDetached(["xdg-open", item.url]);
            break;
        case "cmd":
            if (item.action === "fill")
                return;   // the panel puts arg into the field
            if (item.confirm && confirmKey !== item.key) {
                confirmKey = item.key;
                _rebuild();
                return;
            }
            _runCommand(item);
            break;
        }
        closeRequested();
    }

    function _runCommand(item: var): void {
        switch (item.action) {
        case "timer": Countdown.start(item.arg, "Timer"); break;
        case "focus": Countdown.startFocus(item.arg); break;
        case "cancelTimer": Countdown.cancel(); break;
        case "lock": Controls.lock(); break;
        case "suspend": Quickshell.execDetached(["systemctl", "suspend"]); break;
        case "reboot": Quickshell.execDetached(["systemctl", "reboot"]); break;
        case "poweroff": Quickshell.execDetached(["systemctl", "poweroff"]); break;
        case "logout":
        case "switch": Hyprland.dispatch("hl.dsp.exit()"); break;
        case "dnd": Notifs.toggleDnd(); break;
        case "notifs": Notifs.centerRequested(); break;
        case "clear": Notifs.clearAll(); break;
        case "settings": Quickshell.execDetached(["xdg-open", root.home + "/.local/state/island/settings.json"]); break;
        case "restart-shell": Quickshell.reload(true); break;
        }
    }

    // ---------- usage counts (for ranking apps) ----------

    function usage(id: string): real {
        const u = usageAdapter.apps[id];
        if (!u)
            return 0;
        // halve every two weeks
        const age = (Date.now() - u.t) / 86400000;
        return Math.log2(1 + u.n) * Math.pow(0.5, age / 14);
    }

    function _countLaunch(id: string): void {
        const a = Object.assign({}, usageAdapter.apps);
        const u = a[id] || { n: 0, t: 0 };
        a[id] = { n: u.n + 1, t: Date.now() };
        usageAdapter.apps = a;
    }

    FileView {
        path: root.home + "/.local/state/island/launches.json"
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }
        JsonAdapter {
            id: usageAdapter
            property var apps: ({})
        }
    }
}
