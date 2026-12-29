// What you're doing right now, for the notification rules: playing a game,
// watching something fullscreen, or normal. Also whether you're away, and
// which app is in front. See docs/notifications.md.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import qs

Singleton {
    id: root

    property string activeClass: ""
    property string activeTitle: ""
    property string activeAddress: ""
    property string contentType: ""
    property bool fullscreen: false
    property string monitor: ""          // monitor of the focused window
    readonly property bool game: activeClass !== "" && isGame(activeClass, contentType)
    // "game" | "fullscreen" | "normal"
    readonly property string mode: simulate || (game ? "game" : fullscreen ? "fullscreen" : "normal")
    // testing: pretend to be in a game or fullscreen (`islandctl focus game`)
    property string simulate: ""
    readonly property bool away: idle.isIdle
    property bool locked: false          // set by the lock screen

    // window classes that are games (besides the content-type hint)
    readonly property var gamePatterns: [
        /^steam_app_\d+$/i, /^gamescope$/i, /\.exe$/i, /^(minecraft|osu!?|factorio|terraria|stardew|celeste|hollow ?knight|cs2|dota2|hl2_linux|portal2|rocketleague|retroarch|dolphin-emu|pcsx2|rpcs3|yuzu|ryujinx|citra|cemu|ppsspp|duckstation|xemu|melonds)/i
    ]
    // launchers aren't games
    readonly property var notGames: [/^steam$/i, /^(lutris|heroic|net\.lutris|com\.heroicgameslauncher)/i, /^bottles/i]

    function isGame(cls: string, ct: string): bool {
        if (ct === "game")
            return true;
        if (notGames.some(r => r.test(cls)))
            return false;
        if ((Settings.gameClasses || []).some(g => g && cls.toLowerCase() === String(g).toLowerCase()))
            return true;
        return gamePatterns.some(r => r.test(cls));
    }

    // "com.discordapp.Discord" / "Discord" / "discord.desktop" -> "discord"
    function norm(s: string): string {
        const last = String(s || "").replace(/\.desktop$/i, "").split(".").pop();
        return last.toLowerCase().replace(/[^a-z0-9]/g, "");
    }
    readonly property var browsers: ["firefox", "chrome", "googlechrome", "chromium", "brave", "bravebrowser", "zen", "vivaldi", "microsoftedge", "librewolf", "floorp", "epiphany", "falkon"]
    // a notification from the app that's in front (not counting browsers,
    // whose notifications usually come from another tab)
    function isFront(app: string, desktopEntry: string): bool {
        if (!activeClass || away || game)
            return false;
        const cls = norm(activeClass);
        if (browsers.indexOf(cls) >= 0)
            return false;
        for (const name of [app, desktopEntry]) {
            const n = norm(name);
            if (n && (n === cls || (n.length > 3 && (cls.startsWith(n) || n.startsWith(cls)))))
                return true;
        }
        return false;
    }

    // ---- naming apps from a window's app id
    // The exact desktop entry first, then one that names this window class,
    // and the fuzzy guess only if it's a real app: the guess alone matched
    // com.anthropic.Claude to KDE's hidden "Account Wizard".
    function entryFor(appId: string): var {
        if (!appId)
            return null;
        const exact = DesktopEntries.byId(appId);
        if (exact)
            return exact;
        const lc = appId.toLowerCase();
        const byClass = DesktopEntries.applications.values.find(e => !e.noDisplay && e.startupClass && e.startupClass.toLowerCase() === lc);
        if (byClass)
            return byClass;
        const guess = DesktopEntries.heuristicLookup(appId);
        return guess && !guess.noDisplay ? guess : null;
    }
    // "com.anthropic.Claude" -> "Claude" when there's no entry
    function appName(appId: string): string {
        const e = entryFor(appId);
        if (e && e.name)
            return e.name;
        const last = String(appId || "").replace(/\.desktop$/i, "").split(".").pop();
        return last ? last.charAt(0).toUpperCase() + last.slice(1).replace(/[-_]+/g, " ") : "";
    }

    // ---- reading Hyprland
    function refresh(): void {
        debounce.restart();
    }
    Timer {
        id: debounce
        interval: 60
        onTriggered: {
            active.running = false;
            active.running = true;
        }
    }
    Process {
        id: active
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                let w = null;
                try {
                    w = JSON.parse(text);
                } catch (e) {}
                if (!w || !w.address) {
                    root.activeClass = "";
                    root.activeTitle = "";
                    root.activeAddress = "";
                    root.contentType = "";
                    root.fullscreen = false;
                    return;
                }
                root.activeClass = w.class || w.initialClass || "";
                root.activeTitle = w.title || "";
                root.activeAddress = w.address;
                root.contentType = w.contentType || "";
                root.fullscreen = (w.fullscreen || 0) >= 2;   // 1 is "maximized"
                root.monitor = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            }
        }
    }
    readonly property var watched: ["activewindow", "activewindowv2", "fullscreen", "workspace", "workspacev2", "focusedmon", "focusedmonv2", "closewindow", "openwindow", "movewindow", "movewindowv2", "changefloatingmode", "activespecial", "activespecialv2"]
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.watched.indexOf(event.name) >= 0)
                root.refresh();
        }
    }
    Component.onCompleted: refresh()

    IdleMonitor {
        id: idle
        timeout: 180
        respectInhibitors: true    // a video keeping the screen on means you're watching, not away
    }
}
