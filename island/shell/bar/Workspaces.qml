// Workspace dots: 1–4 always, more as they exist. Wide = focused,
// bright = has windows. Click to go, scroll to step. The stacked apps follow
// when the desktop has a stack.
import Quickshell.Hyprland
import QtQuick
import qs
import qs.components

Island {
    id: root
    padding: 12
    spacing: 7
    growRight: true

    readonly property var wsList: Hyprland.workspaces.values.filter(w => w.id > 0)
    readonly property int count: Math.max(4, ...wsList.map(w => w.id))

    function wsById(id: int): var {
        return wsList.find(w => w.id === id) ?? null;
    }
    function go(target: string): void {
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + target + " })");
    }

    onWheel: dy => go(dy < 0 ? '"e+1"' : '"e-1"')

    Repeater {
        model: root.count

        delegate: Rectangle {
            id: dot
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: root.wsById(wsId)
            readonly property bool focused: ws !== null && ws.focused
            readonly property bool occupied: ws !== null && ws.toplevels.values.length > 0

            anchors.verticalCenter: parent.verticalCenter
            width: focused ? 24 : 8
            height: 8
            radius: 4
            color: focused ? Theme.primary : occupied ? Theme.text : Theme.faint

            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 200 } }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go(String(dot.wsId))
            }
        }
    }

    StackSection {}
}
