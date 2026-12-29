// Short-lived volume / brightness / mic readouts for the pill.
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    id: root

    property string kind: ""      // "volume" | "brightness" | "mic" | "app" (one window muted)
    property string label: ""     // the app, for "app"
    property real value: 0        // 0..1
    property bool muted: false
    property bool active: false
    property bool _armed: false   // ignore the initial values at startup

    function show(k: string, v: real, m: bool): void {
        if (!_armed)
            return;
        kind = k;
        value = v;
        muted = m;
        active = true;
        hide.restart();
    }

    // one window's own audio (AppMute); shown even right after startup
    function showApp(name: string, m: bool): void {
        kind = "app";
        label = name;
        value = 1;
        muted = m;
        active = true;
        hide.restart();
    }

    Connections {
        target: Audio
        function onVolumeChanged() { root.show("volume", Audio.volume, Audio.muted); }
        function onMutedChanged() { root.show("volume", Audio.volume, Audio.muted); }
        function onMicMutedChanged() { root.show("mic", 1, Audio.micMuted); }
    }

    Timer {
        id: hide
        interval: 1400
        onTriggered: root.active = false
    }
    Timer {
        interval: 2500
        running: true
        onTriggered: root._armed = true
    }
}
