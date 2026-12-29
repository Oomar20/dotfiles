// What's playing: MPRIS players (browsers, Spotify...) plus the mpv-based
// ytmusic daemon, read from its JSON IPC socket. Controls for ytmusic go
// through ~/.config/ytmusic/ytmusic-ctl.sh so its own logic still applies.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick
import qs

Singleton {
    id: root

    readonly property string ytSocket: "/tmp/ytmusic-socket"
    readonly property string ytCtl: Quickshell.env("HOME") + "/.config/ytmusic/ytmusic-ctl.sh"

    // ---- ytmusic (mpv) state
    property bool ytPresent: false
    property bool ytPaused: true
    property bool ytIdle: true
    property string ytRawTitle: ""
    property string ytPath: ""
    property real ytLastPlayed: 0
    readonly property bool ytPlaying: ytPresent && !ytPaused && !ytIdle && ytRawTitle !== ""

    // ---- MPRIS state
    readonly property var players: Mpris.players.values
    readonly property var playingMpris: players.find(p => p.isPlaying) ?? null
    property var lastMpris: null
    property real lastMprisAt: 0
    onPlayingMprisChanged: {
        if (playingMpris) {
            lastMpris = playingMpris;
            lastMprisAt = Date.now();
        }
    }
    onYtPlayingChanged: if (ytPlaying) ytLastPlayed = Date.now()

    // ---- Firefox browsers (Zen too) show one tab at a time, the last one
    // that started, and stay on it after it pauses even if another tab is
    // still playing: pause a video and the music behind it is gone. When a
    // paused tab may be covering another one and the browser can still be
    // heard, Stop makes it let go of the paused tab and go back to the other.
    Instantiator {
        model: Mpris.players
        delegate: Scope {
            id: tab
            required property MprisPlayer modelData
            readonly property bool firefox: modelData.dbusName.includes(".MediaPlayer2.firefox.")
            readonly property bool playing: modelData.isPlaying
            readonly property string track: modelData.metadata["xesam:url"] || modelData.trackTitle
            // another tab may still be playing underneath this one
            property bool covering: false
            readonly property bool listening: firefox && covering && !playing
            property string stopped: ""
            property int stops: 0

            onTrackChanged: if (playing) covering = true
            onListeningChanged: {
                settle.stop();
                stops = 0;
                heard.running = listening;
            }
            // already paused when the shell (re)starts: what came before is unknown
            Component.onCompleted: covering = !playing

            function letGo(): void {
                stopped = track;
                stops++;
                modelData.stop();
                settle.restart();
            }

            Process {
                id: heard
                command: ["python3", "-I", Quickshell.shellPath("services/heard.py"), tab.modelData.desktopEntry]
                onExited: (code, status) => {
                    if (!tab.listening)
                        return;
                    if (status !== 0) // the last pause's, cut short by a quick play
                        running = true;
                    else if (code === 0)
                        tab.letGo();
                    else
                        tab.covering = false;
                }
            }
            // still paused: either on another paused tab, or there's nothing else
            Timer {
                id: settle
                interval: 700
                onTriggered: {
                    if (tab.track !== "" && tab.track !== tab.stopped && tab.stops < 8)
                        tab.letGo();
                    else
                        tab.covering = false;
                }
            }
        }
    }

    // ---- the one source shown: "mpris", "yt" or ""
    readonly property var mp: {
        if (playingMpris)
            return playingMpris;
        if (ytPlaying)
            return null;
        if (lastMpris && players.indexOf(lastMpris) >= 0 && lastMprisAt >= ytLastPlayed)
            return lastMpris;
        return null;
    }
    readonly property bool isYt: mp === null && ytPresent && ytRawTitle !== "" && !ytIdle
    readonly property bool hasSource: mp !== null || isYt

    readonly property bool playing: mp ? mp.isPlaying : ytPlaying
    readonly property string title: mp ? mp.trackTitle : isYt ? _ytSplit.title : ""
    readonly property string artist: mp ? mp.trackArtist : isYt ? _ytSplit.artist : ""
    readonly property string artUrl: mp ? mp.trackArtUrl : isYt ? _ytArt : ""
    readonly property string appName: mp ? mp.identity : isYt ? "YouTube Music" : ""

    // ---- position (seconds). Updated once a second while `tracking` is set
    // (by whatever shows a scrubber), so nothing polls when it's hidden.
    property bool tracking: false
    property bool lyricsTracking: false
    property real position: 0
    property real ytLength: 0
    readonly property real length: mp ? (mp.lengthSupported ? mp.length : 0) : isYt ? ytLength : 0
    readonly property bool canSeek: mp ? mp.canSeek && mp.positionSupported : isYt

    function seek(sec: real): void {
        if (mp) {
            mp.position = sec;
        } else if (isYt && ytSock.connected) {
            ytSock.write(JSON.stringify({ command: ["set_property", "time-pos", sec] }) + "\n");
            ytSock.flush();
        }
        position = sec;
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: (root.tracking || root.lyricsTracking) && root.hasSource
        onTriggered: {
            if (root.mp) {
                root.position = root.mp.position;
            } else if (root.isYt && ytSock.connected) {
                ytSock.write(JSON.stringify({ command: ["get_property", "time-pos"], request_id: 7 }) + "\n");
                ytSock.flush();
            }
        }
    }

    // shown in the pill while playing, and for a while after pausing
    property bool _linger: false
    readonly property bool active: hasSource && title !== "" && (playing || _linger)
    onPlayingChanged: {
        if (playing) {
            lingerTimer.stop();
            _linger = false;
        } else if (hasSource) {
            _linger = true;
            lingerTimer.restart();
        }
    }
    Timer {
        id: lingerTimer
        interval: Settings.mediaLingerSec * 1000
        onTriggered: root._linger = false
    }

    // ---- controls
    function toggle(): void {
        if (mp) mp.togglePlaying();
        else if (ytPresent) _yt("play-pause");
        else Quickshell.execDetached(["playerctl", "play-pause"]);
    }
    function next(): void {
        if (mp) mp.next();
        else if (ytPresent) _yt("next");
        else Quickshell.execDetached(["playerctl", "next"]);
    }
    function previous(): void {
        if (mp) mp.previous();
        else if (ytPresent) _yt("prev");
        else Quickshell.execDetached(["playerctl", "previous"]);
    }
    function _yt(cmd: string): void {
        Quickshell.execDetached([ytCtl, cmd]);
    }

    // "Artist - Song (Official Video)" -> { artist, title }
    readonly property var _ytSplit: {
        let t = ytRawTitle.replace(/\s*[\(\[][^\)\]]*(official|video|audio|lyric|visuali[sz]er|hd|4k|mv)[^\)\]]*[\)\]]/gi, "").trim();
        const i = t.indexOf(" - ");
        return i > 0 ? { artist: t.slice(0, i), title: t.slice(i + 3) } : { artist: "", title: t };
    }
    readonly property string _ytArt: {
        const m = ytPath.match(/(?:v=|youtu\.be\/|\/shorts\/)([\w-]{11})/);
        return m ? "https://i.ytimg.com/vi/" + m[1] + "/mqdefault.jpg" : "";
    }

    // ---- mpv JSON IPC
    Socket {
        id: ytSock
        path: root.ytSocket
        onConnectedChanged: {
            root.ytPresent = connected;
            if (connected) {
                const props = ["pause", "media-title", "path", "idle-active", "duration"];
                write(props.map((p, i) => JSON.stringify({ command: ["observe_property", i + 1, p] })).join("\n") + "\n");
                flush();
            } else {
                root.ytIdle = true;
            }
        }
        onError: {}
        parser: SplitParser {
            onRead: line => {
                let ev;
                try {
                    ev = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (ev.request_id === 7) {
                    if (typeof ev.data === "number")
                        root.position = ev.data;
                    return;
                }
                if (ev.event !== "property-change")
                    return;
                switch (ev.name) {
                case "pause": root.ytPaused = ev.data === true; break;
                case "media-title": root.ytRawTitle = ev.data || ""; break;
                case "path": root.ytPath = ev.data || ""; break;
                case "idle-active": root.ytIdle = ev.data === true; break;
                case "duration": root.ytLength = typeof ev.data === "number" ? ev.data : 0; break;
                }
            }
        }
    }

    // (re)connect while the daemon isn't reachable; only try when the
    // socket file exists, so a stopped player doesn't flood the log
    Process {
        id: ytProbe
        command: ["test", "-S", root.ytSocket]
        onExited: code => { if (code === 0) ytSock.connected = true; }
    }
    Timer {
        interval: 3000
        running: !ytSock.connected
        repeat: true
        triggeredOnStart: true
        onTriggered: ytProbe.running = true
    }
}
