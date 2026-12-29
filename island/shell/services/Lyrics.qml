// Synced lyrics from LRCLIB (lrclib.net, free, no key) for the song that's
// playing. `line` is the current line, kept in time while the pill shows it.
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    id: root

    property var lines: []          // [{ t: seconds, text }]
    property string line: ""
    property string _for: ""
    readonly property bool available: Settings.lyrics && lines.length > 0
    readonly property bool active: available && Media.playing

    readonly property string key: Media.hasSource ? Media.artist + "\u0001" + Media.title : ""
    onKeyChanged: fetchTimer.restart()

    // wait for the track info to settle (title and artist arrive separately)
    Timer {
        id: fetchTimer
        interval: 700
        onTriggered: root.fetch()
    }

    property var _cache: ({})

    function fetch(): void {
        lines = [];
        line = "";
        const k = key;
        _for = k;
        if (!k || !Settings.lyrics || !Media.title)
            return;
        if (_cache[k] !== undefined) {
            lines = _cache[k];
            return;
        }
        const title = Media.title, artist = Media.artist || "", len = Media.length;
        const done = parsed => {
            if (root._for !== k)
                return;
            const c = Object.assign({}, root._cache);
            c[k] = parsed;
            root._cache = c;
            root.lines = parsed;
        };
        // exact match first; YouTube titles often need the search instead
        let url = "https://lrclib.net/api/get?track_name=" + encodeURIComponent(title) + "&artist_name=" + encodeURIComponent(artist);
        if (len > 0)
            url += "&duration=" + Math.round(len);
        _get(url, j => {
            const found = j && j.syncedLyrics ? root.parse(j.syncedLyrics) : [];
            if (found.length)
                return done(found);
            _get("https://lrclib.net/api/search?q=" + encodeURIComponent((artist + " " + title).trim()), list => {
                const hit = (list || []).find(x => x.syncedLyrics && (len <= 0 || Math.abs((x.duration || 0) - len) < 6));
                done(hit ? root.parse(hit.syncedLyrics) : []);
            });
        });
    }

    function _get(url: string, cb: var): void {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            let j = null;
            if (xhr.status === 200) {
                try {
                    j = JSON.parse(xhr.responseText);
                } catch (e) {}
            }
            cb(j);
        };
        xhr.open("GET", url);
        xhr.setRequestHeader("User-Agent", "Island shell (Quickshell)");
        xhr.send();
    }

    // "[01:23.45] text" -> { t: 83.45, text }
    function parse(lrc: string): var {
        const out = [];
        for (const raw of lrc.split("\n")) {
            const m = raw.match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/);
            if (m)
                out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text: m[3].trim() });
        }
        return out;
    }

    // follow the song: Media.position is read once a second; in between,
    // count forward from the last reading
    property real _at: 0
    property real _atTime: 0
    Connections {
        target: Media
        function onPositionChanged() {
            root._at = Media.position;
            root._atTime = Date.now();
        }
    }
    Binding {
        target: Media
        property: "lyricsTracking"
        value: true
        when: root.active
    }
    Timer {
        interval: 200
        repeat: true
        running: root.active
        onTriggered: {
            const pos = root._at + (Media.playing ? (Date.now() - root._atTime) / 1000 : 0) + 0.25;
            let cur = "";
            for (const l of root.lines) {
                if (l.t > pos)
                    break;
                cur = l.text;
            }
            if (cur !== root.line)
                root.line = cur;
        }
    }
}
