// Sharp copies of app icons, drawn by icons.py at the exact size they're
// shown. Ask with want(), then read made[key]: a file URL, "" when there's no
// sharp copy (use the plain icon), or undefined while it's being drawn.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property var made: ({})
    property var _queue: []
    property var _asked: ({})

    function keyFor(source: string, px: int): string {
        return px + ":" + source;
    }
    function want(key: string): void {
        if (_asked[key])
            return;
        _asked[key] = true;
        _queue.push(key);
        batch.restart();
    }

    function _set(found: var): void {
        made = Object.assign({}, made, found);
    }

    // the icons of a whole bar go in one run
    Timer {
        id: batch
        interval: 10
        onTriggered: {
            if (draw.running || !root._queue.length)
                return;
            draw.keys = root._queue;
            root._queue = [];
            draw.running = true;
        }
    }
    Process {
        id: draw
        property var keys: []
        command: ["python3", "-I", Quickshell.shellPath("services/icons.py"), ...keys]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line);
                    root._set({ [d.key]: d.path ? "file://" + d.path : "" });
                } catch (e) {
                    console.warn("icons: unreadable line:", e);
                }
            }
        }
        stderr: SplitParser { onRead: line => console.warn("icons:", line) }
        // anything it didn't answer falls back to the plain icon
        onRunningChanged: {
            if (running)
                return;
            const left = {};
            for (const k of keys)
                if (root.made[k] === undefined)
                    left[k] = "";
            if (Object.keys(left).length)
                root._set(left);
            batch.restart();
        }
    }
}
