// A red "muted" badge in the top-right corner while a fullscreen window or
// game is muted on its own (Super+Mute), where the bar and its app badge are
// hidden. Overlay layer, takes no input, so the game keeps every click.
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.components
import qs.services

PanelWindow {
    id: win

    readonly property bool wanted: AppMute.focusedMuted && Focus.mode !== "normal" && !Focus.locked

    screen: Quickshell.screens.find(s => s.name === Focus.monitor) ?? Quickshell.screens[0]
    visible: wanted || badge.opacity > 0
    color: "transparent"
    anchors { top: true; right: true }
    implicitWidth: 64
    implicitHeight: 64
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "island-muted"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Rectangle {
        id: badge
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.edge
        width: 36
        height: 36
        radius: 11
        color: Qt.rgba(0, 0, 0, 0.55)
        border.width: 2
        border.color: Theme.danger
        opacity: win.wanted ? 1 : 0
        scale: win.wanted ? 1 : 0.7
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }

        Icon {
            anchors.centerIn: parent
            code: 0xf6a9
            size: 16
            color: Theme.danger
        }
    }
}
