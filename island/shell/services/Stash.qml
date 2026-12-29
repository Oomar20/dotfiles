// The stash: files dropped on the pill or the home panel, kept as links to
// where they are (nothing is copied), ready to be dragged back out.
// Kept in ~/.local/state/island/stash.json.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property var items: adapter.items   // newest first: [{ path, name, dir, added }]
    readonly property int count: items.length
    readonly property var last: items[0] ?? null

    // urls: file:// URLs (from a drop) or plain paths
    function add(urls: var): int {
        const now = Date.now();
        const fresh = [];
        for (let u of urls) {
            u = String(u);
            if (u.startsWith("file://"))
                u = decodeURIComponent(u.slice(7));
            if (!u.startsWith("/") || fresh.some(f => f.path === u))
                continue;
            const name = u.replace(/\/$/, "").split("/").pop();
            fresh.push({ path: u, name: name, dir: u.endsWith("/"), added: now });
        }
        if (fresh.length)
            adapter.items = fresh.concat(adapter.items.filter(i => !fresh.some(f => f.path === i.path))).slice(0, 50);
        return fresh.length;
    }
    function remove(path: string): void {
        adapter.items = adapter.items.filter(i => i.path !== path);
    }
    function clear(): void {
        adapter.items = [];
    }
    function open(path: string): void {
        Quickshell.execDetached(["xdg-open", path]);
    }

    // drop entries whose file is gone
    function prune(): void {
        if (items.length)
            exists.running = true;
    }
    Process {
        id: exists
        command: ["sh", "-c", 'for f in "$@"; do [ -e "$f" ] && printf "%s\\n" "$f"; done', "sh"].concat(root.items.map(i => i.path))
        stdout: StdioCollector {
            onStreamFinished: {
                const keep = text.split("\n").filter(l => l);
                adapter.items = adapter.items.filter(i => keep.indexOf(i.path) >= 0);
            }
        }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/island/stash.json"
        onAdapterUpdated: writeAdapter()
        onLoaded: root.prune()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }
        JsonAdapter {
            id: adapter
            property var items: []
        }
    }
}
