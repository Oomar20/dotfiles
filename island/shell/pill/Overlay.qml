// The island over fullscreen windows and games, where the bar is hidden.
// A compact pill on the overlay layer, top centre of the monitor you're on.
// It never takes the keyboard and only the pill takes clicks, so the game
// keeps every input; the surface exists only while something shows.
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.services

PanelWindow {
    id: win

    // shown over these, and only these
    readonly property var allowed: ["osd", "code", "offer", "message", "timerDone", "device", "transfer"]
    readonly property bool wanted: Focus.mode !== "normal" && !Focus.locked && !pill.idle
    property bool out: false            // on screen (drives the slide)

    screen: Quickshell.screens.find(s => s.name === Focus.monitor) ?? Quickshell.screens[0]
    visible: wanted || out || slide.running
    color: "transparent"
    anchors.top: true
    implicitWidth: 760
    implicitHeight: Theme.barTop + Theme.pillTallHeight + 28
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "island-overlay"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // clicks outside the pill go to the game
    mask: Region { item: pill }

    onWantedChanged: {
        if (wanted)
            appear.restart();
        else
            leave.restart();
    }
    // a frame for the surface to map before it slides in
    Timer { id: appear; interval: 16; onTriggered: { leave.stop(); win.out = true; } }
    // linger a moment so back-to-back items don't bounce
    Timer { id: leave; interval: 220; onTriggered: if (!win.wanted) win.out = false }

    Pill {
        id: pill
        only: win.allowed
        compact: true
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.out ? Theme.barTop : -height - 6
        opacity: win.out ? 1 : 0
        scale: win.out ? 1 : 0.92
        transformOrigin: Item.Top
        layer.enabled: scale < 0.999
        layer.smooth: true
        Behavior on y { NumberAnimation { id: slide; duration: 380; easing.type: win.out ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 } }
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutQuint } }

        // darker underneath, so it reads over bright games and videos
        Rectangle {
            z: -1
            anchors.fill: parent
            radius: parent.radius
            color: Qt.rgba(0, 0, 0, 0.4)
        }
    }
}
