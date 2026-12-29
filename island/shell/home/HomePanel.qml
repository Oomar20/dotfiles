// The home panel: the day, what's playing, your to-dos and the stash.
// Drops from the pill when you click it (or with `islandctl home`) and stays
// until Esc, a click elsewhere or a second click.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs
import qs.components
import qs.services

PanelWindow {
    id: root
    required property var bar
    property var pill

    property bool shown: false
    // the focus grab starts a moment after opening: started in the same
    // instant the panel takes the keyboard, Hyprland clears it at once
    property bool grabReady: false
    onShownChanged: {
        grabReady = false;
        if (shown) {
            dayView.offset = 0;
            todos.toTop();
            grabStart.restart();
            Panels.opened(root);
        }
    }
    Timer { id: grabStart; interval: 60; onTriggered: root.grabReady = root.shown }
    // opens and closes only by clicking the clock pill (or the date island,
    // or the keybind); stays until Esc, a click outside, or toggling again
    property bool grabbed: false
    Connections {
        target: Panels
        function onOpened(who) { if (who !== root && root.shown) root.hide(); }
    }
    // Closing: click its button again, or click anywhere else (the bar,
    // another app, the desktop). The focus grab covers only the panel, so
    // any click outside it ends the grab; the button click that ended it
    // must not reopen it, hence closedAt.
    property real closedAt: 0
    function _justClosed(): bool { return Date.now() - closedAt < 400; }

    function toggle(): void {
        if (shown) {
            hide();
        } else if (!_justClosed()) {
            grabbed = true;
            shown = true;
        }
    }
    function hide(): void {
        shown = false;
        grabbed = false;
        todos.input.focus = false;
    }

    screen: bar.screen
    anchors.top: true
    margins.top: Theme.barTop + Theme.barHeight + 6
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 780
    // fixed: resizing the window while the panel grows would make it jump
    implicitHeight: 800
    color: "transparent"
    // always mapped, so opening starts on the very first frame; while
    // closed it's empty and takes no input
    visible: true
    // empty while closed: clicks go through to the windows below
    readonly property bool takesInput: shown || panel.reveal > 0.01
    mask: Region {
        x: panel.x
        y: 0
        width: root.takesInput ? panel.width : 0
        height: root.takesInput ? panel.y + panel.height : 0
    }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "island-panel-home"
    // Exclusive only for the moment it takes to get the keyboard. Held any
    // longer, Hyprland can't focus the workspace you switch to, and closing
    // the panel would throw you back to the window on the old one.
    WlrLayershell.keyboardFocus: !shown ? WlrKeyboardFocus.None : grabReady ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    // Esc closes it: the panel takes the keyboard while open (a click
    // outside closes it anyway, so nothing else is waiting to type)
    Shortcut {
        sequence: "Escape"
        enabled: root.shown
        context: Qt.WindowShortcut
        onActivated: root.hide()
    }


    HyprlandFocusGrab {
        active: root.grabbed && root.shown && root.grabReady
        windows: [root]
        onCleared: {
            root.closedAt = Date.now();
            root.hide();
        }
    }

    // only poll the song position while the panel is up
    Binding {
        target: Media
        property: "tracking"
        value: true
        when: root.shown
    }

    // ---------- panel ----------

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        // 0 closed .. 1 open. The panel unfolds down from the bar at full
        // opacity, so Hyprland's blur grows with its shape instead of
        // switching on halfway through a fade; the content follows a beat later.
        property real reveal: root.shown ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: root.shown ? Theme.unfoldInMs : Theme.unfoldOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InOutCubic } }
        readonly property real contentIn: Math.max(0, Math.min(1, (reveal - 0.3) / 0.7))
        readonly property real fullHeight: col.implicitHeight + 44
        width: Math.round(760 * (0.9 + 0.1 * reveal))
        height: Math.round(Theme.unfoldFrom + (fullHeight - Theme.unfoldFrom) * reveal)
        y: Math.round(-8 * (1 - reveal))
        radius: 26
        opacity: Math.min(1, reveal * 5)
        clip: true
        border.color: Theme.islandBorder
        border.width: 1
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }

        // drawn as one picture while it moves: no text jitter while scaling,
        // no cards showing through each other while fading
        Keys.onEscapePressed: root.hide()

        // files dropped anywhere on the panel go to the stash
        DropArea {
            id: drop
            anchors.fill: parent
            onEntered: drag => { if (!drag.hasUrls) drag.accepted = false; }
            onDropped: drop => {
                Stash.add(drop.urls);
                drop.accept(Qt.CopyAction);
            }
        }

        Column {
            id: col
            y: 22 - Math.round(10 * (1 - panel.contentIn))
            width: 760 - 48
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 24
            opacity: panel.contentIn
            layer.enabled: opacity > 0 && opacity < 0.999
            layer.smooth: true

            DayView {
                id: dayView
                width: parent.width
                height: implicitHeight
            }

            MediaRow {
                width: parent.width
                visible: Media.hasSource
            }

            // always this tall: longer lists scroll (half a line shows
            // there's more)
            Item {
                width: parent.width
                height: 190
                TodoList {
                    id: todos
                    width: parent.width - stash.width - 28
                    height: parent.height
                    onEventAdded: start => {
                        const days = Math.round((Agenda.dayStart(start) - dayView.today) / 86400000);
                        if (days >= 0 && days < 7)
                            dayView.offset = days;
                    }
                }
                StashBox {
                    id: stash
                    anchors.right: parent.right
                    width: 292
                    height: parent.height
                    receiving: drop.containsDrag
                }
            }
        }
    }
}
