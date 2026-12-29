// User settings, kept in ~/.local/state/island/settings.json.
// Created with defaults on first run, reloaded when edited by hand.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    property alias wallpaper: adapter.wallpaper
    property alias pinned: adapter.pinned
    property alias location: adapter.location
    property alias pillOrder: adapter.pillOrder
    property alias clock24h: adapter.clock24h
    property alias mediaLingerSec: adapter.mediaLingerSec
    property alias dnd: adapter.dnd
    property alias timerSound: adapter.timerSound
    property alias timerVolume: adapter.timerVolume
    property alias searchEngine: adapter.searchEngine
    property alias searchExclude: adapter.searchExclude
    property alias name: adapter.name
    property alias nightTemp: adapter.nightTemp
    property alias eventLeadMin: adapter.eventLeadMin
    property alias lyrics: adapter.lyrics
    property alias widgetsLeft: adapter.widgetsLeft
    property alias widgetsRight: adapter.widgetsRight
    property alias worldClocks: adapter.worldClocks
    property alias pomodoroHold: adapter.pomodoroHold
    property alias wallpaperDirs: adapter.wallpaperDirs
    property alias notifyFocusedApp: adapter.notifyFocusedApp
    property alias notifyFullscreen: adapter.notifyFullscreen
    property alias notifyGame: adapter.notifyGame
    property alias gameClasses: adapter.gameClasses
    property alias systemToasts: adapter.systemToasts
    property alias notifyLowFrom: adapter.notifyLowFrom
    property alias receive: adapter.receive
    property alias receiveName: adapter.receiveName
    property alias receiveFolder: adapter.receiveFolder
    property alias receiveCopy: adapter.receiveCopy

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/island/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter
            property string wallpaper: Quickshell.env("HOME") + "/Pictures/wallpapers/train-sideview.png"
            // desktop entry ids, in bar order
            property var pinned: ["kitty", "org.kde.dolphin", "app.zen_browser.zen", "discord", "dev.zed.Zed", "md.obsidian.Obsidian"]
            // { name, latitude, longitude }; empty = looked up from the system time zone
            property var location: ({})
            // pill states, highest priority first; anything not active falls back to the clock
            property var pillOrder: ["osd", "code", "offer", "message", "device", "drop", "event", "timerDone", "transfer", "timer", "media"]
            // Do Not Disturb: notifications go to the history without showing in the pill
            property bool dnd: false
            property bool clock24h: true
            // how long a paused song stays in the pill
            property int mediaLingerSec: 60
            // sound when a timer ends; "" = silent. Volume is 0..1 of the output volume
            property string timerSound: "/usr/share/sounds/ocean/stereo/completion-success.oga"
            property real timerVolume: 0.25
            // web search from the launcher; %s is the query
            property string searchEngine: "https://www.google.com/search?q=%s"
            // folders file search skips (fd --exclude patterns, relative to home)
            // first name for the greeting; "" = from your account
            property string name: ""
            // night light colour temperature (K)
            property int nightTemp: 4000
            // an event takes over the pill this many minutes before it starts
            property int eventLeadMin: 30
            // show synced lyrics (LRCLIB) in the pill while music plays
            property bool lyrics: true
            // bar widgets, in order. Available: claude, todo, github, pomodoro, forecast,
            // worldtime, screentime, topcpu, wallpaper
            property var widgetsLeft: ["claude"]
            property var widgetsRight: ["todo", "wallpaper"]
            property var worldClocks: [{ "name": "London", "tz": "Europe/London" }]
            // Pomodoro work rounds hold notifications (Do not disturb)
            property bool pomodoroHold: true
            // folders the wallpaper picker shows (Wallhaven downloads go to the first)
            property var wallpaperDirs: [Quickshell.env("HOME") + "/Pictures/wallpapers"]
            // notifications (docs/notifications.md)
            // pop up even when they come from the app you're looking at
            property bool notifyFocusedApp: false
            // over fullscreen windows: "all" | "important" | "none"
            property string notifyFullscreen: "all"
            // while playing: "important" (calls, codes, alarms, critical) | "none"
            property string notifyGame: "important"
            // extra window classes that count as games
            property var gameClasses: []
            // short notes for the charger, Wi-Fi, power mode, Do not disturb
            property bool systemToasts: true
            // apps whose low-priority notifications still pop up (the Claude
            // app marks "task done" and "needs your input" as low)
            property var notifyLowFrom: ["claude"]
            // receive files from phones and computers with LocalSend
            property bool receive: true
            // the name they see; "" = the LocalSend app's, or the hostname
            property string receiveName: ""
            property string receiveFolder: Quickshell.env("HOME") + "/Documents/LocalSend"
            // put accepted files, and texts and links, on the clipboard when they arrive
            property bool receiveCopy: true
            property var searchExclude: ["node_modules", ".git", "target", "build", "dist", "__pycache__", "drive_c", "Games", "mozilla-source", "go/pkg"]
        }
    }
}
