// The stack (Hyprland window group) on the desktop you're on: its windows in
// tab order and which one is showing. Empty when there isn't one. Super+T
// makes a stack, see hypr/hyprland.lua.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

Singleton {
    id: root

    property var windows: []        // [{ address, cls, title }]
    property string current: ""     // address of the one showing

    function focus(address: string): void {
        Hyprland.dispatch('hl.dsp.focus({ window = "address:' + address + '" })');
    }

    function _take(json: string): void {
        let monitors, clients;
        try {
            [monitors, clients] = JSON.parse(json);
        } catch (e) {
            return;
        }
        const mon = monitors.find(m => m.focused);
        // an open special workspace (Super+S) covers the desktop under it
        const ws = !mon ? "" : mon.specialWorkspace && mon.specialWorkspace.name ? mon.specialWorkspace.name : mon.activeWorkspace.name;
        const here = clients.filter(c => c.mapped && c.workspace.name === ws && c.grouped && c.grouped.length > 1);
        // with several stacks, the one used last; its last used window is the
        // one showing
        here.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        const top = here.length ? here[0] : null;
        const list = !top ? [] : top.grouped.map(a => clients.find(c => c.address === a)).filter(c => c)
            .map(c => ({ address: c.address, cls: c.class || c.initialClass || "", title: c.title || "" }));
        current = top ? top.address : "";
        // a new list rebuilds the icons, so only when the windows changed
        const key = l => l.map(w => w.address + w.cls).join();
        if (key(list) !== key(windows))
            windows = list;
    }

    function refresh(): void {
        debounce.restart();
    }
    Timer {
        id: debounce
        interval: 40
        onTriggered: {
            read.running = false;
            read.running = true;
        }
    }
    Process {
        id: read
        command: ["sh", "-c", "printf '[%s,%s]' \"$(hyprctl -j monitors)\" \"$(hyprctl -j clients)\""]
        stdout: StdioCollector {
            onStreamFinished: root._take(text)
        }
    }
    readonly property var watched: ["activewindowv2", "workspacev2", "focusedmonv2", "activespecialv2", "openwindow", "closewindow", "movewindowv2", "togglegroup", "moveintogroup", "moveoutofgroup"]
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.watched.indexOf(event.name) >= 0)
                root.refresh();
        }
    }
    Component.onCompleted: refresh()
}
