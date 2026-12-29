// The drop-down a bar widget opens: placed under the widget, closes on a
// click elsewhere or Esc.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs
import qs.services

PanelWindow {
    id: root
    required property var bar
    property Item widget: null
    property bool shown: false

    // Closing: click its button again, or click anywhere else (the bar,
    // another app, the desktop). The focus grab covers only the panel, so
    // any click outside it ends the grab; the button click that ended it
    // must not reopen it, hence closedAt.
    property real closedAt: 0
    function _justClosed(): bool { return Date.now() - closedAt < 400; }
    property bool grabReady: false
    onShownChanged: {
        grabReady = false;
        if (shown) {
            grabStart.restart();
            Panels.opened(root);
        }
    }
    Timer { id: grabStart; interval: 60; onTriggered: root.grabReady = root.shown }
    Connections {
        target: Panels
        function onOpened(who) { if (who !== root && root.shown) root.shown = false; }
    }

    function toggle(w: Item): void {
        if (shown && widget === w) {
            shown = false;
            return;
        }
        // the click on this widget's own button just closed it
        if (!shown && widget === w && _justClosed())
            return;
        widget = w;
        const p = w.mapToItem(null, 0, 0);
        const width = w.panelWidth;
        left = Math.max(Theme.edge, Math.min(bar.width - width - Theme.edge, p.x + w.width / 2 - width / 2));
        shown = true;
    }

    property real left: 0
    screen: bar.screen
    anchors.top: true
    anchors.left: true
    margins.top: Theme.barTop + Theme.barHeight + 6
    margins.left: left
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: widget ? widget.panelWidth : 360
    // resized once per change, not every frame (see QuickPanel)
    implicitHeight: Math.max(40, Math.max(loader.item ? loader.item.implicitHeight + 32 : 0, card.height) + 10)
    color: "transparent"
    // always mapped so opening starts on the first frame (see HomePanel)
    visible: true
    // empty while closed: clicks go through to the windows below
    readonly property bool takesInput: shown || card.reveal > 0.01
    mask: Region {
        x: card.x
        y: 0
        width: root.takesInput ? card.width : 0
        height: root.takesInput ? card.y + card.height : 0
    }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "island-panel-widget"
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
        onActivated: root.shown = false
    }


    HyprlandFocusGrab {
        active: root.shown && root.grabReady
        windows: [root]
        onCleared: {
            root.closedAt = Date.now();
            root.shown = false;
        }
    }

    Rectangle {
        id: card
        // 0 closed .. 1 open. The panel unfolds down from the bar at full
        // opacity, so Hyprland's blur grows with its shape instead of
        // switching on halfway through a fade; the content follows a beat later.
        property real reveal: root.shown ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: root.shown ? Theme.unfoldInMs : Theme.unfoldOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InOutCubic } }
        readonly property real contentIn: Math.max(0, Math.min(1, (reveal - 0.3) / 0.7))
        property real fullHeight: loader.item ? loader.item.implicitHeight + 32 : Theme.unfoldFrom
        Behavior on fullHeight { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
        width: parent.width
        height: Math.round(Theme.unfoldFrom + (fullHeight - Theme.unfoldFrom) * reveal)
        y: Math.round(-8 * (1 - reveal))
        radius: 24
        opacity: Math.min(1, reveal * 5)
        border.color: Theme.islandBorder
        border.width: 1
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }

        clip: true
        Keys.onEscapePressed: root.shown = false

        Loader {
            id: loader
            x: 16
            y: 16 - Math.round(10 * (1 - card.contentIn))
            width: parent.width - 32
            opacity: card.contentIn
            layer.enabled: opacity > 0 && opacity < 0.999
            layer.smooth: true
            // keep the content alive while fading out
            active: root.widget !== null
            sourceComponent: root.widget ? root.widget.panel : null
        }
    }
}
