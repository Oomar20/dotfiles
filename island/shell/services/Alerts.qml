// Island's own notifications, all through Notifs.post() so they follow the
// same rules as app notifications (docs/notifications.md): battery, charger,
// Wi-Fi, power mode, Do not disturb, windows asking for attention,
// microphone / screen sharing in use, and events starting while you're busy.
pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick
import qs

Singleton {
    id: root

    readonly property bool ready: true
    // ignore the first values at startup (and after a reload)
    property bool _armed: false
    Timer { interval: 4000; running: true; onTriggered: root._armed = true }

    function toast(glyph: int, summary: string, body: string, accent: color): void {
        if (!_armed || !Settings.systemToasts)
            return;
        Notifs.post({ kind: "toast", glyph: glyph, summary: summary, body: body, accent: accent });
    }

    // ---- battery
    property int _batLevel: 100          // last warning step: 100 (none), 20, 10, 5
    Connections {
        target: Controls
        function onChargingChanged() {
            if (!Controls.hasBattery)
                return;
            if (Controls.charging) {
                root._batLevel = 100;
                root.toast(0xf0e7, "Charging", Math.round(Controls.batPct) + "%", Theme.primary);
            } else {
                root.toast(0xf241, "On battery", Math.round(Controls.batPct) + "%" + (Controls.batTime ? " · " + Controls.batTime : ""), Theme.textDim);
            }
        }
        function onFullChanged() {
            if (Controls.full)
                root.toast(0xf240, "Fully charged", "You can unplug", Theme.primary);
        }
        function onBatPctChanged() {
            if (!root._armed || !Controls.hasBattery || Controls.charging)
                return;
            const p = Controls.batPct;
            const step = p <= 5 ? 5 : p <= 10 ? 10 : p <= 20 ? 20 : 100;
            if (step >= root._batLevel)
                return;
            root._batLevel = step;
            Notifs.post({
                glyph: step <= 10 ? 0xf244 : 0xf243,
                accent: Theme.danger,
                urgency: step <= 10 ? "critical" : "normal",
                important: true,
                summary: step <= 5 ? "Plug in now" : "Battery low",
                body: Math.round(p) + "%" + (Controls.batTime ? " · " + Controls.batTime : ""),
                keep: false,
                run: () => {}
            });
        }
    }

    // ---- network
    property string _net: ""
    Connections {
        target: Net
        function onNameChanged() { netNote.restart(); }
        function onOnlineChanged() { netNote.restart(); }
    }
    // Wi-Fi flaps for a moment while roaming: only say what stuck
    Timer {
        id: netNote
        interval: 1500
        onTriggered: {
            const now = Net.online ? Net.name : "";
            if (now === root._net)
                return;
            const was = root._net;
            root._net = now;
            if (now)
                root.toast(Net.wired ? 0xf6ff : 0xf1eb, was ? "Switched network" : "Connected", now, Theme.primary);
            else
                root.toast(0xf1eb, "Offline", was ? "Lost " + was : "No network", Theme.danger);
        }
    }
    Component.onCompleted: _net = Net.online ? Net.name : ""

    // ---- power mode and Do not disturb
    Connections {
        target: Controls
        function onSaverChanged() {
            root.toast(0xf06c, Controls.saver ? "Power saver on" : "Power saver off", "", Theme.tertiary);
        }
        function onPerformanceChanged() {
            if (Controls.performance)
                root.toast(0xf135, "Performance mode", "", Theme.tertiary);
        }
    }
    Connections {
        target: Settings
        function onDndChanged() {
            root.toast(Settings.dnd ? 0xf1f6 : 0xf0f3, Settings.dnd ? "Do not disturb on" : "Do not disturb off",
                Settings.dnd ? "Only calls, codes and alarms" : "", Theme.textDim);
        }
    }

    // ---- windows asking for attention (Hyprland "urgent")
    // Apps often ask for attention as they start (Dolphin does): a window
    // that opened in the last few seconds doesn't count, and a request only
    // shows if the window still isn't in front a moment later.
    property var _urgentAt: ({})
    property var _openedAt: ({})
    property var _pending: ({})
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "openwindow")
                root._openedAt[String(event.data).split(",")[0].replace(/^0x/, "")] = Date.now();
            else if (event.name === "urgent")
                root._urgent(event.data);
        }
    }
    function _window(a: string): var {
        return Hyprland.toplevels.values.find(w => String(w.address).replace(/^0x/, "") === a) || null;
    }
    function _urgent(addr: string): void {
        if (!_armed)
            return;
        // (Hyprland reports "urgent" before "openwindow", so the opened
        // check runs after the wait)
        _pending[String(addr).replace(/^0x/, "")] = Date.now();
        urgentCheck.restart();
    }
    Timer {
        id: urgentCheck
        interval: 1500
        onTriggered: {
            const due = Object.keys(root._pending);
            root._pending = {};
            for (const a of due)
                root._urgentNow(a);
        }
    }
    function _urgentNow(a: string): void {
        if (Date.now() - (_openedAt[a] || 0) < 6000)
            return;
        const t = _window(a);
        if (!t || t.activated || Focus.activeAddress.replace(/^0x/, "") === a)
            return;
        // Hyprland's class when the Wayland handle has no app id yet
        const ipc = t.lastIpcObject || {};
        const appId = (t.wayland && t.wayland.appId) || ipc.class || ipc.initialClass || "";
        const name = Focus.appName(appId) || "A window";
        // once a minute per window, and not right after that app notified anyway
        const now = Date.now();
        if (now - (_urgentAt[a] || 0) < 60000)
            return;
        const n = Focus.norm(appId);
        if (Notifs.history.some(e => now - e.time < 8000 && (Focus.norm(e.appId) === n || Focus.norm(e.app) === n)))
            return;
        _urgentAt[a] = now;
        Notifs.post({
            app: name, appId: appId, icon: appId,
            summary: name + " wants your attention",
            body: t.title || "",
            run: () => { if (t.wayland) t.wayland.activate(); }
        });
    }

    // ---- microphone, camera and screen sharing
    // who's using what right now: { mic: ["Discord"], camera: [], screen: [] }
    readonly property var nodes: Pipewire.nodes.values
    PwObjectTracker { objects: root.nodes.filter(n => n.isStream) }
    readonly property var ignoreApps: ["quickshell", "qs", "pavucontrol", "cava", "pwvucontrol", "easyeffects", "helvum", "qpwgraph"]
    function _who(n: var): string {
        const p = n.properties || {};
        return p["application.name"] || p["application.process.binary"] || p["node.description"] || p["node.name"] || "An app";
    }
    readonly property var using: {
        const mic = [], camera = [], screen = [];
        for (const n of nodes) {
            const p = n.properties || {};
            const cls = String(p["media.class"] || ""), name = String(n.name || p["node.name"] || "");
            const bin = String(p["application.process.binary"] || p["application.name"] || "").toLowerCase();
            if (ignoreApps.some(x => bin === x || bin.startsWith(x + " ")))
                continue;
            const who = _who(n);
            if (cls === "Stream/Input/Audio" && p["stream.monitor"] !== "true" && !/monitor/i.test(name) && mic.indexOf(who) < 0)
                mic.push(who);
            else if (cls === "Stream/Input/Video" && camera.indexOf(who) < 0)
                camera.push(who);
            else if (name.startsWith("xdph") && screen.indexOf("Screen") < 0)
                screen.push("Screen");
        }
        return { mic: mic, camera: camera, screen: screen };
    }
    // "screen" | "camera" | "mic" | "": what the dot by the pill shows
    readonly property string privacy: using.screen.length ? "screen" : using.camera.length ? "camera" : using.mic.length ? "mic" : ""
    readonly property string privacyText: using.screen.length ? "Sharing your screen"
        : using.camera.length ? "Camera · " + using.camera.join(", ")
        : using.mic.length ? "Microphone · " + using.mic.join(", ") : ""
    onPrivacyChanged: privacyNote.restart()
    property string _privacy: ""
    // brief streams (a sound test, a peak meter) don't count
    Timer {
        id: privacyNote
        interval: 1200
        onTriggered: {
            const p = root.privacy;
            if (p === root._privacy)
                return;
            root._privacy = p;
            if (!p || !root._armed)
                return;
            Notifs.post({
                kind: "toast",
                glyph: p === "screen" ? 0xf108 : p === "camera" ? 0xf030 : 0xf130,
                accent: p === "mic" ? Theme.timer : Theme.danger,
                summary: p === "screen" ? "Screen sharing started" : p === "camera" ? "Camera on" : "Microphone in use",
                body: p === "screen" ? "" : root.privacyText.split(" · ")[1] || ""
            });
        }
    }

    // ---- events starting while the bar is hidden or you're in a game
    property var _eventsSaid: []
    Timer {
        interval: 15000
        repeat: true
        running: true
        onTriggered: {
            const e = Agenda.soon;
            if (!e || Focus.mode === "normal" || root._eventsSaid.indexOf(e.id) >= 0)
                return;
            const mins = Math.round((e.start - Date.now()) / 60000);
            if (mins > 2)
                return;
            root._eventsSaid = root._eventsSaid.concat([e.id]);
            Notifs.post({
                glyph: 0xf133, accent: Theme.tertiary, important: true,
                summary: mins > 0 ? "In " + mins + " min · " + e.title : "Starting now · " + e.title,
                body: e.meet ? "Click to join" : (e.location || ""),
                run: () => Agenda.openEvent(e)
            });
        }
    }
}
