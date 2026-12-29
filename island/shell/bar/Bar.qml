// The top bar: islands on the left and right, the pill in the middle.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import qs
import qs.home
import qs.pill
import qs.quick
import qs.services
import qs.widgets

PanelWindow {
    id: bar
    anchors { top: true; left: true; right: true }
    // tall enough for a notification shown large (and its shadow); windows
    // only make room for the bar itself, and clicks outside the islands and
    // the pill go through to them
    implicitHeight: Theme.barTop + Theme.pillTallHeight + 28
    exclusiveZone: Theme.barTop + Theme.barHeight
    mask: Region {
        x: 0
        y: 0
        width: bar.width
        height: Theme.barTop + Theme.barHeight
        Region { item: pill }
    }
    color: "transparent"
    WlrLayershell.namespace: "island-bar"

    Row {
        x: Theme.edge
        y: Theme.barTop
        spacing: Theme.gap

        Workspaces { id: workspaces }
        StatsIsland {
            id: stats
            panelShown: widgetPanel.shown && widgetPanel.widget === stats
            onOpened: sortBy => bar.openTasks(sortBy)
        }
        WidgetSlot {
            id: leftWidgets
            budget: bar.width / 2 - bar.pillRoom / 2 - Theme.gap - clock.implicitWidth - Theme.gap
                - Theme.edge - workspaces.width - stats.width - Theme.gap * 2
            names: Settings.widgetsLeft
            onOpened: w => widgetPanel.toggle(w)
        }
    }

    // shadow under the pill while it's large, so it stands off the windows
    Rectangle {
        x: pill.x
        y: pill.y + 6
        width: pill.width
        height: pill.height
        radius: pill.radius
        color: "black"
        opacity: pill.expanded ? 0.28 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        layer.enabled: visible
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1
            blurMax: 32
        }
    }

    Pill {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.barTop
        onClicked: home.toggle()
    }

    // microphone (amber), camera or screen sharing (red) in use
    Rectangle {
        anchors.left: pill.right
        anchors.leftMargin: 6
        anchors.verticalCenter: pill.verticalCenter
        width: 7
        height: 7
        radius: 3.5
        color: Alerts.privacy === "mic" ? Theme.timer : Theme.danger
        opacity: Alerts.privacy ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // The clock steps out of the pill while the pill shows something else.
    // room kept for the pill so widgets don't crowd it
    readonly property real pillRoom: Math.max(pill.width, 410)

    ClockIsland {
        id: clock
        anchors.right: pill.left
        anchors.rightMargin: Theme.gap
        y: Theme.barTop
        // out of the way while a new notification shows large
        shown: !pill.showingClock && !pill.expanded
        clickable: true
        onClicked: home.toggle()
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Theme.edge
        y: Theme.barTop
        spacing: Theme.gap

        WidgetSlot {
            id: rightWidgets
            dropFromStart: true
            budget: bar.width / 2 - bar.pillRoom / 2 - Theme.gap
                - Theme.edge - apps.width - status.width - Theme.gap * 2
            names: Settings.widgetsRight
            onOpened: w => widgetPanel.toggle(w)
        }
        AppsIsland { id: apps }
        StatusIsland {
            id: status
            onBellClicked: center.toggle()
            onControlsClicked: controls.toggle()
        }
    }

    NotifCenter {
        id: center
        bar: bar
    }
    HomePanel {
        id: home
        bar: bar
        pill: pill
    }
    QuickPanel {
        id: controls
        bar: bar
    }
    WidgetPanel {
        id: widgetPanel
        bar: bar
    }

    function openTasks(sortBy: string): void {
        widgetPanel.toggle(stats);
        if (stats.panelShown)
            Procs.sortBy = sortBy;
    }

    readonly property bool onFocusedMonitor: {
        const m = Hyprland.focusedMonitor;
        return !m || !bar.screen || m.name === bar.screen.name;
    }
    Connections {
        target: Notifs
        function onCenterRequested() { if (bar.onFocusedMonitor) center.toggle(); }
    }
    Connections {
        target: Panels
        function onHomeRequested() { if (bar.onFocusedMonitor) home.toggle(); }
        function onControlsRequested(section) { if (bar.onFocusedMonitor) controls.openAt(section); }
        function onWidgetRequested(name) { if (!bar.onFocusedMonitor) return; name === "tasks" ? bar.openTasks("cpu") : leftWidgets.open(name) || rightWidgets.open(name); }
    }
}
