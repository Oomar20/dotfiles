// Wallpaper picker data: pictures in Settings.wallpaperDirs, and Wallhaven
// search (safe-for-work only, no API key), loaded a page at a time. A
// Wallhaven pick is downloaded into the first folder, then set. Removing a
// picture moves it to the trash (gio trash), so it can be restored.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs

Singleton {
    id: root

    // --- your pictures
    property var local: []            // absolute paths, newest first
    readonly property ListModel pictures: ListModel {}   // { path }, same order
    readonly property string folder: Settings.wallpaperDirs[0] ?? (Quickshell.env("HOME") + "/Pictures")

    // --- Wallhaven
    // Results live in a ListModel so a new page is appended without
    // resetting the grid (and its scroll position).
    readonly property ListModel results: ListModel {}    // { wid, thumb, full, res, favs }
    property string query: ""
    // relevance (needs a query) | toplist | hot | date_added | random
    property string sorting: "toplist"
    property int page: 0
    property int lastPage: 0
    property int total: 0
    property bool searching: false
    property string error: ""
    property bool loadFailed: false   // the last page didn't load: offer Retry
    readonly property bool hasMore: page > 0 && page < lastPage
    property string _seed: ""          // keeps "random" stable across pages
    property var _seen: ({})
    property int _req: 0
    property var _xhr: null

    // --- downloads: one at a time, in click order
    property var queue: []            // [{ id, full }], the first is downloading
    readonly property string downloading: queue.length ? queue[0].id : ""
    property string wanted: ""        // last clicked: becomes the wallpaper when it lands

    function scan(): void {
        list.running = false;
        list.command = ["sh", "-c", 'for d; do find "$d" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \\) -printf "%T@ %p\\n"; done 2>/dev/null | sort -rn | cut -d" " -f2-', "sh"].concat(Settings.wallpaperDirs);
        list.running = true;
    }

    function set(path: string): void {
        Settings.wallpaper = path;
    }

    // the saved copy of a Wallhaven id, or ""
    function savedPath(id: string): string {
        const tag = "/wallhaven-" + id + ".";
        for (const p of local)
            if (p.indexOf(tag) >= 0)
                return p;
        return "";
    }

    // Moves a picture to the trash. Never the current wallpaper.
    function remove(path: string): void {
        if (!path || path === Settings.wallpaper)
            return;
        run(["gio", "trash", "--", path], code => {
            if (code !== 0) {
                root.error = "Couldn't move " + path.split("/").pop() + " to the trash";
                return;
            }
            const i = root.local.indexOf(path);
            if (i >= 0) {
                root.local = root.local.filter(p => p !== path);
                root.pictures.remove(i);
            }
        });
    }

    // A new search. q may be empty: "relevance" then falls back to the top list.
    function search(q: string, sort: string): void {
        query = (q ?? "").trim();
        if (sort)
            sorting = sort;
        page = 0;
        lastPage = 0;
        total = 0;
        _seed = "";
        _seen = {};
        results.clear();
        load(1);
    }

    // the next page, if there is one and nothing is loading
    // (not after a failure: scrolling shouldn't hammer Wallhaven; Retry does)
    function more(): void {
        if (hasMore && !searching && !loadFailed)
            load(page + 1);
    }

    function retry(): void {
        if (page === 0)
            search(query, sorting);
        else
            load(page + 1);
    }

    function load(p: int): void {
        const req = ++_req;           // whatever an older request brings back is ignored
        if (_xhr)
            _xhr.abort();
        error = "";
        loadFailed = false;
        searching = true;
        const sort = sorting === "relevance" && !query ? "toplist" : sorting;
        let url = "https://wallhaven.cc/api/v1/search?categories=110&purity=100&atleast=1920x1080&ratios=landscape"
            + "&sorting=" + sort + "&page=" + p;
        if (sort === "toplist")
            url += "&topRange=1M";
        if (sort === "random" && _seed)
            url += "&seed=" + _seed;
        if (query)
            url += "&q=" + encodeURIComponent(query);

        const xhr = new XMLHttpRequest();
        _xhr = xhr;
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || req !== root._req)
                return;
            root._xhr = null;
            timeout.stop();
            root.searching = false;
            if (xhr.status !== 200) {
                root.loadFailed = true;
                root.error = xhr.status === 429 ? "Wallhaven wants a break: try again in a minute"
                    : xhr.status === 0 ? "Couldn't reach Wallhaven"
                    : "Wallhaven didn't answer (" + xhr.status + ")";
                return;
            }
            try {
                const res = JSON.parse(xhr.responseText);
                const seen = root._seen;
                for (const d of res.data) {
                    // pages shift while you scroll (new uploads, votes)
                    if (seen[d.id])
                        continue;
                    seen[d.id] = true;
                    root.results.append({ wid: d.id, thumb: d.thumbs.small, full: d.path, res: d.resolution, favs: d.favorites });
                }
                root.page = res.meta.current_page;
                root.lastPage = res.meta.last_page;
                root.total = res.meta.total;
                if (res.meta.seed)
                    root._seed = res.meta.seed;
            } catch (e) {
                root.loadFailed = true;
                root.error = "Couldn't read Wallhaven's answer";
            }
        };
        xhr.open("GET", url);
        xhr.send();
        timeout.restart();
    }

    // A click on a Wallhaven result: set it, downloading it first if needed.
    // Clicks during a download queue up; the last one clicked is set.
    function fetch(id: string, full: string): void {
        const have = savedPath(id);
        if (have) {
            wanted = "";
            set(have);
            return;
        }
        wanted = id;
        if (queue.some(q => q.id === id))
            return;
        queue = queue.concat([{ id: id, full: full }]);
        if (queue.length === 1)
            _next();
    }

    function _next(): void {
        if (!queue.length)
            return;
        const item = queue[0];
        const dest = folder + "/wallhaven-" + item.id + item.full.slice(item.full.lastIndexOf("."));
        run(["sh", "-c", 'mkdir -p "${1%/*}" && curl -fsSL --max-time 120 -A "Island shell" -o "$1.part" "$2" && mv -f "$1.part" "$1" || { rm -f "$1.part"; exit 1; }', "sh", dest, item.full], code => {
            if (code === 0) {
                if (root.local.indexOf(dest) < 0) {
                    root.local = [dest].concat(root.local);
                    root.pictures.insert(0, { path: dest });
                }
                if (root.wanted === item.id) {
                    root.wanted = "";
                    root.set(dest);
                }
            } else {
                root.error = "Couldn't download " + item.id;
                if (root.wanted === item.id)
                    root.wanted = "";
            }
            root.queue = root.queue.slice(1);
            root._next();
        });
    }

    // runs a command, then done(exitCode)
    function run(cmd: var, done: var): void {
        const p = runner.createObject(root, { command: cmd });
        p.done = done;
        p.running = true;
    }

    Component {
        id: runner
        Process {
            id: proc
            property var done: null
            onExited: code => {
                if (proc.done)
                    proc.done(code);
                Qt.callLater(() => proc.destroy());
            }
        }
    }

    Timer {
        id: timeout
        interval: 15000
        onTriggered: {
            if (!root._xhr)
                return;
            root._req++;
            root._xhr.abort();
            root._xhr = null;
            root.searching = false;
            root.loadFailed = true;
            root.error = "Wallhaven took too long to answer";
        }
    }

    Process {
        id: list
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = text.split("\n").filter(l => l);
                root.local = paths;
                root.pictures.clear();
                for (const p of paths)
                    root.pictures.append({ path: p });
            }
        }
    }
}
