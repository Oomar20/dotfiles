// Windows whose own audio is muted (Super+Mute or Super+Shift+A run
// ~/.local/bin/mute-focused). The bar badges their app icon, a corner badge
// shows over fullscreen windows and games, and toggling shows in the pill.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick
import qs

Singleton {
    id: root

    property var windows: []            // [{address, class, title, muted}] that are playing
    readonly property var muted: windows.filter(w => w.muted)
    readonly property var mutedClasses: muted.map(w => w.class)
    readonly property bool focusedMuted: Focus.activeAddress !== "" && muted.some(w => w.address === Focus.activeAddress)
    property string label: ""           // app last toggled, for the pill

    function classMuted(cls: string): bool {
        return mutedClasses.indexOf(cls) >= 0;
    }

    // from mute-focused: show it, then re-read
    function toggled(cls: string, isMuted: bool): void {
        label = Focus.appName(cls) || cls;
        Osd.showApp(label, isMuted);
        refresh();
    }

    // playback streams coming, going or (un)muting anywhere (pavucontrol too)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream)
    PwObjectTracker { objects: root.streams }
    readonly property string signature: streams.map(n => n.id + (n.audio && n.audio.muted ? "m" : "")).join(",")
    onSignatureChanged: refresh()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "openwindow" || event.name === "closewindow")
                root.refresh();
        }
    }

    function refresh(): void {
        debounce.restart();
    }
    Timer {
        id: debounce
        interval: 150
        onTriggered: {
            status.running = false;
            status.running = true;
        }
    }
    Process {
        id: status
        command: [Quickshell.env("HOME") + "/.local/bin/mute-focused", "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.windows = JSON.parse(text) || [];
                } catch (e) {}
            }
        }
    }
    Component.onCompleted: refresh()
}
