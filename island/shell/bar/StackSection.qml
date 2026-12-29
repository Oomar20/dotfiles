// The apps stacked on this desktop, after the workspace dots. Only there
// while the desktop has a stack. Click an icon to bring that window up.
import QtQuick
import qs
import qs.components
import qs.services

Row {
    id: root
    readonly property bool shown: Stack.windows.length > 1
    // the last stack, so the icons can fade out after it's gone
    property var items: []

    spacing: 0
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.fadeMs } }

    function sync(): void {
        if (Stack.windows.length > 1)
            items = Stack.windows;
    }
    Component.onCompleted: sync()
    Connections {
        target: Stack
        function onWindowsChanged() { root.sync(); }
    }

    // divider
    Item {
        width: 8
        height: Theme.barHeight
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 14
            color: Theme.faint
        }
    }

    Repeater {
        model: root.items

        delegate: Item {
            id: tab
            required property var modelData
            readonly property bool current: modelData.address === Stack.current
            readonly property var entry: Focus.entryFor(modelData.cls)

            width: 26
            height: Theme.barHeight

            AppIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -2
                size: 20
                sharp: true
                source: tab.entry && tab.entry.icon ? tab.entry.icon : tab.modelData.cls
                fallback: 0xf2d2
                opacity: tab.current || area.containsMouse ? 1 : 0.45
                scale: area.containsMouse ? 1.15 : 1
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                width: tab.current ? 10 : 3
                height: 3
                radius: 1.5
                color: tab.current ? Theme.primary : Theme.textDim
                Behavior on width { NumberAnimation { duration: 200 } }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Stack.focus(tab.modelData.address)
            }
        }
    }
}
