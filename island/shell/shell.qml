//@ pragma Env QS_ICON_THEME=breeze-dark
// Island shell entry point (Quickshell). Run with: qs -c island
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.bar
import qs.lock
import qs.pill
import qs.search
import qs.switcher
import qs.services

ShellRoot {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property var modelData

            Wallpaper { screen: perScreen.modelData }
            Bar { screen: perScreen.modelData }
        }
    }

    Search { id: search }

    Lock { id: lock }
    // notifications rules need to know (docs/notifications.md)
    Binding { target: Focus; property: "locked"; value: lock.locked }

    // the island over fullscreen windows and games
    Overlay {}
    // corner badge over a fullscreen window or game that's muted on its own
    MutedBadge {}
    // system notes (battery, charger, Wi-Fi, windows asking for attention…)
    readonly property bool _alerts: Alerts.ready
    Connections {
        target: Panels
        function onLockRequested() { lock.lock(); }
    }
    GlobalShortcut {
        appid: "island"
        name: "lock"
        description: "Lock the screen"
        onPressed: lock.lock()
    }
    IpcHandler {
        target: "lock"
        function lock(): void { lock.lock(); }
        function isLocked(): bool { return lock.locked; }
        // only in the nested test window, where nobody can type a password
        function testUnlock(): string {
            if (Quickshell.env("ISLAND_NESTED") !== "1")
                return "only in the nested session";
            lock.locked = false;
            return "unlocked";
        }
    }

    // Keybinds call these through Hyprland (hl.dsp.global("island:search")),
    // which is quicker than starting a process.
    GlobalShortcut {
        appid: "island"
        name: "search"
        description: "Open or close Island search"
        onPressed: search.toggle()
    }

    Switcher { id: switcher }
    GlobalShortcut {
        appid: "island"
        name: "switch"
        description: "Alt+Tab: next window"
        onPressed: switcher.open(1, true)
    }
    GlobalShortcut {
        appid: "island"
        name: "switch-back"
        description: "Alt+Shift+Tab: previous window"
        onPressed: switcher.open(-1, true)
    }

    // Commands for islandctl:  qs ipc -c island call <target> <function> [args]
    IpcHandler {
        target: "island"
        function wallpaper(path: string): void { Settings.wallpaper = path; }
        function getWallpaper(): string { return Settings.wallpaper; }
        // reload the shell's files (same as "Reload Island" in search)
        function reload(): void { Quickshell.reload(true); }
    }
    IpcHandler {
        target: "search"
        function toggle(): void { search.toggle(); }
        function open(text: string): void { search.open(text); }
        function close(): void { search.close(); }
        // same as pressing Enter in the panel
        function enter(): void { search.enter(); }
        function query(text: string): string { Launcher.query = text; return JSON.stringify(Launcher.results.map(r => r.kind + ": " + r.title)); }
    }
    IpcHandler {
        target: "switcher"
        // opened from IPC it stays until Enter/Esc/click (no Alt to let go of)
        function open(): void { switcher.open(1, false); }
        function next(): void { switcher.move(1); }
        function previous(): void { switcher.move(-1); }
        function filter(text: string): void { switcher.filter = text; switcher.current = 0; }
        function commit(): void { switcher.commit(-1); }
        function closeSelected(): void { switcher.closeWindow(switcher.current); }
        function close(): void { switcher.close(); }
        function list(): string { return JSON.stringify(switcher.shownWindows.map((w, i) => (i === switcher.current ? "> " : "  ") + w.appName + ": " + w.title)); }
    }
    IpcHandler {
        target: "panels"
        function home(): void { Panels.homeRequested(); }
        function controls(section: string): void { Panels.controlsRequested(section); }
    }
    IpcHandler {
        target: "agenda"
        function add(text: string): string { return Agenda.quickAdd(text) || "nothing to add"; }
        function parse(text: string): string { return JSON.stringify(Agenda.parse(text)); }
        function status(): string {
            const c = Daemon.calendar;
            const st = !Daemon.connected ? "islandd is not running"
                : c.status === "no-client" ? "Google Calendar: no OAuth client yet (see README)"
                : c.status === "signed-out" ? "Google Calendar: signed out (islandctl calendar login)"
                : c.status === "ok" ? "Google Calendar: signed in, " + (c.events || []).length + " events"
                : "Google Calendar: " + (c.error || c.status);
            return st + "\nlocal events: " + Agenda.events.filter(e => e.source === "local").length + ", to-dos: " + Agenda.todos.length;
        }
        function soon(): string { return JSON.stringify(Agenda.soon); }
    }
    IpcHandler {
        target: "stash"
        function add(path: string): int { return Stash.add([path]); }
        function list(): string { return JSON.stringify(Stash.items.map(i => i.path)); }
        function clear(): void { Stash.clear(); }
    }
    IpcHandler {
        target: "receive"
        // files offered over LocalSend
        function accept(): string { return Transfers.accept(); }
        function decline(): string { return Transfers.decline(); }
        function cancel(): string { return Transfers.cancel(); }
        function on(): string { Settings.receive = true; return "receiving: on"; }
        function off(): string { Settings.receive = false; return "receiving: off"; }
        function status(): string {
            return !Daemon.connected ? "islandd is not running"
                : ({ off: "off", ready: "ready, visible as " + Daemon.localsend.name + ", saving to " + Settings.receiveFolder,
                    app: "the LocalSend app is open and receives instead; close it", error: "could not start (journalctl --user -u islandd)" })[Transfers.status] ?? Transfers.status;
        }
    }
    IpcHandler {
        target: "pomodoro"
        // preset: 0 = 25/5, 1 = 50/10, 2 = 15/3
        function start(preset: int): void { Pomodoro.start(preset); }
        function skip(): void { Pomodoro.skip(); }
        function stop(): void { Pomodoro.stop(); }
        function status(): string {
            return JSON.stringify({ phase: Pomodoro.phase, round: Pomodoro.round, label: Countdown.label, remaining: Countdown.remaining, dnd: Settings.dnd });
        }
    }
    IpcHandler {
        target: "devices"
        // shows the "connected" card in the pill, e.g. preview "Buds Pro" 80
        function preview(name: string, percent: int): void { Devices.show(name, percent / 100, "audio-headset", percent <= 15); }
    }
    IpcHandler {
        target: "widgets"
        function open(name: string): void { Panels.widgetRequested(name); }
    }
    IpcHandler {
        target: "daemon"
        function state(topic: string): string { return JSON.stringify(Daemon[topic] ?? null); }
        function lyrics(): string { return JSON.stringify({ available: Lyrics.available, lines: Lyrics.lines.length, line: Lyrics.line }); }
    }
    IpcHandler {
        target: "timer"
        function start(spec: string): string { return Countdown.startSpec(spec); }
        function cancel(): void { Countdown.cancel(); }
    }
    IpcHandler {
        target: "appmute"
        // from ~/.local/bin/mute-focused after it toggles the focused window
        function toggled(windowClass: string, muted: bool): void { AppMute.toggled(windowClass, muted); }
        function refresh(): void { AppMute.refresh(); }
        function status(): string { return JSON.stringify({ focusedMuted: AppMute.focusedMuted, muted: AppMute.muted.map(w => w.class), streams: AppMute.signature }); }
    }
    IpcHandler {
        target: "osd"
        function brightness(percent: int): void { Osd.show("brightness", percent / 100, false); }
    }
    IpcHandler {
        target: "notifs"
        function dnd(): string { Notifs.toggleDnd(); return Settings.dnd ? "do not disturb: on" : "do not disturb: off"; }
        function clear(): void { Notifs.clearAll(); }
        function count(): int { return Notifs.count; }
        function center(): void { Notifs.centerRequested(); }
        function copyCode(): string { const c = Notifs.code ? Notifs.code.code : ""; Notifs.copyCode(); return c ? "copied" : "no code"; }
        function serving(): bool { return Notifs.serving; }
        // samples: message burst critical call code progress toast low island
        function test(kind: string): string { return Notifs.test(kind); }
        function simulate(mode: string): string { Focus.simulate = mode === "normal" || mode === "off" ? "" : mode; return focus(); }
        function focus(): string {
            return JSON.stringify({ mode: Focus.mode, context: Notifs.context, app: Focus.activeClass,
                contentType: Focus.contentType, fullscreen: Focus.fullscreen, away: Focus.away, locked: Focus.locked,
                showing: Notifs.latest ? Notifs.latest.summary : null, waiting: Notifs.waiting, held: Notifs.held.length,
                privacy: Alerts.privacy, notificationServer: Notifs.owner });
        }
    }
    IpcHandler {
        target: "media"
        function toggle(): void { Media.toggle(); }
        function next(): void { Media.next(); }
        function previous(): void { Media.previous(); }
        function status(): string { return JSON.stringify({ title: Media.title, artist: Media.artist, app: Media.appName, playing: Media.playing, active: Media.active }); }
    }
}
