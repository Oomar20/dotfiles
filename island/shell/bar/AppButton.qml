// One app in the apps island. Click: focus (or cycle its windows), or launch
// if it isn't running. Middle-click: always launch a new one.
import Quickshell
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: root
    property string appId
    property var windows: []

    // reading applications.values makes this re-run once entries are loaded
    readonly property var entry: DesktopEntries.applications.values.length >= 0
        ? Focus.entryFor(appId) : null
    readonly property bool running: windows.length > 0
    readonly property bool focused: windows.some(w => w.activated)
    // one of its windows is muted on its own (Super+Mute)
    readonly property bool muted: AppMute.mutedClasses.length > 0 && windows.some(w => AppMute.classMuted(w.appId))

    implicitWidth: 32
    implicitHeight: Theme.barHeight

    function launch(): void {
        if (entry)
            Launcher.launchEntry(entry.id);
    }
    function cycle(): void {
        const i = windows.findIndex(w => w.activated);
        windows[i < 0 ? windows.length - 1 : (i + 1) % windows.length].activate();
    }

    // apps without an icon get a plain window glyph
    AppIcon {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -2
        size: 24
        sharp: true
        source: root.entry && root.entry.icon ? root.entry.icon : root.appId
        fallback: 0xf2d2
        opacity: root.muted ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        scale: area.containsMouse ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
    }

    // red "muted" badge on the icon's top-right corner
    Rectangle {
        x: 15
        y: 0
        width: 18
        height: 18
        radius: 9
        color: Theme.danger
        border.width: 2
        border.color: Theme.islandBase
        visible: opacity > 0
        opacity: root.muted ? 1 : 0
        scale: root.muted ? 1 : 0.5
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

        Icon {
            anchors.centerIn: parent
            code: 0xf6a9
            size: 9
            color: "white"
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        visible: root.running
        width: root.focused ? 10 : root.windows.length > 1 ? 6 : 3
        height: 3
        radius: 1.5
        color: root.focused ? Theme.primary : Theme.textDim
        Behavior on width { NumberAnimation { duration: 200 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: m => (m.button === Qt.MiddleButton || !root.running) ? root.launch() : root.cycle()
    }
}
