// Alt+Tab: windows as cards with live thumbnails, most recent first.
//   Alt+Tab / Alt+Shift+Tab  next / previous (Hyprland binds, island:switch*)
//   release Alt              focus the selected window
//   1–9                      focus that card       Del  close the selected window
//   type                     filter (then Enter focuses, releasing Alt no longer does)
//   Esc                      cancel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs
import qs.components
import qs.services

PanelWindow {
    id: root

    property bool shown: false
    property bool sticky: false        // opened by IPC or typed into: Alt release doesn't commit
    property string screenName: ""
    property var windows: []           // all, most recent first
    property string filter: ""
    property int current: 0
    property int _pendingStep: 0       // Tab presses that arrived before the list did

    readonly property var shownWindows: {
        const q = filter.trim().toLowerCase();
        if (!q)
            return windows;
        return windows.filter(w => Launcher.score(q, w.title) > 0 || Launcher.score(q, w.appName) > 0 || Launcher.score(q, w.cls) > 0);
    }

    // hover selects a card only once the mouse moved since the last key press
    MouseIntent { id: mouse }
    onFilterChanged: mouse.rest()

    // ---------- opening / moving / committing ----------

    function open(step: int, keyboard: bool): void {
        if (shown) {
            move(step);
            return;
        }
        const m = Hyprland.focusedMonitor;
        screenName = m ? m.name : "";
        sticky = !keyboard;
        filter = "";
        filterInput.text = "";
        _pendingStep = step;
        clients.running = true;
    }

    function move(step: int): void {
        mouse.rest();
        const n = shownWindows.length;
        if (n)
            current = (current + step + n) % n;
    }

    function _takeClients(json: string): void {
        let list;
        try {
            list = JSON.parse(json);
        } catch (e) {
            return;
        }
        // a waiting file picker comes back with the window that opened it (hypr/hyprland.lua)
        list = list.filter(c => c.mapped && c.focusHistoryID >= 0 && c.class !== "" && !(c.workspace && c.workspace.name === "special:picker-waiting"));
        list.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        windows = list.map(c => {
            const entry = Focus.entryFor(c.class);
            const ws = c.workspace ? c.workspace.name : "";
            return {
                address: c.address,
                title: c.title || c.class,
                cls: c.class,
                appName: entry ? entry.name : c.class,
                icon: entry ? entry.icon : c.class,
                hidden: ws.startsWith("special"),
                workspace: ws,
                focused: c.focusHistoryID === 0,
                centerX: Math.round(c.at[0] + c.size[0] / 2),
                centerY: Math.round(c.at[1] + c.size[1] / 2)
            };
        });
        if (!windows.length)
            return;
        mouse.rest();
        // the first step lands on the previous window, like a normal Alt+Tab
        current = windows.length > 1 ? (_pendingStep > 0 ? 1 : windows.length - 1) : 0;
        shown = true;
        filterInput.forceActiveFocus();
        if (!sticky)
            altCheck.restart();
    }

    // index -1 = the selected card
    function commit(index: int): void {
        const w = shownWindows[index >= 0 ? index : current];
        close();
        if (!w)
            return;
        // Focus once the panel has let go of the keyboard; otherwise Hyprland
        // hands focus back to the window that had it before the panel.
        _target = w;
        _byKey = true;
        focusLater.restart();
    }

    property var _target: null
    property bool _byKey: false        // picked with the keyboard, not by clicking its card
    Timer {
        id: focusLater
        interval: 60
        onTriggered: {
            const w = root._target;
            root._target = null;
            if (!w)
                return;
            if (w.hidden) {
                // show the special workspace it lives on first
                const mon = Hyprland.focusedMonitor;
                const sp = mon && mon.lastIpcObject && mon.lastIpcObject.specialWorkspace ? mon.lastIpcObject.specialWorkspace.name : "";
                if (sp !== w.workspace)
                    Hyprland.dispatch('hl.dsp.workspace.toggle_special("' + w.workspace.replace(/^special:/, "") + '")');
            }
            Hyprland.dispatch('hl.dsp.focus({ window = "address:' + w.address + '" })');
            // take the mouse along, or its next nudge focuses the window it was over
            if (root._byKey)
                Hyprland.dispatch("hl.dsp.cursor.move({ x = " + w.centerX + ", y = " + w.centerY + " })");
        }
    }

    function closeWindow(index: int): void {
        const w = shownWindows[index];
        if (!w)
            return;
        Hyprland.dispatch('hl.dsp.window.close({ window = "address:' + w.address + '" })');
        windows = windows.filter(x => x.address !== w.address);
        if (!shownWindows.length)
            close();
        else if (current >= shownWindows.length)
            current = shownWindows.length - 1;
    }

    function close(): void {
        shown = false;
        altCheck.stop();
    }

    // ---------- window list ----------

    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._takeClients(text)
        }
    }

    // Fallback for noticing Alt being let go: ask Hyprland every 80 ms.
    // (The panel also sees the key release itself when it has focus in time.)
    Timer {
        id: altCheck
        interval: 80
        repeat: true
        onTriggered: if (!altProc.running) altProc.running = true
    }
    Process {
        id: altProc
        command: ["hyprctl", "repl", 'return hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R")']
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.shown && !root.sticky && text.trim() === "false")
                    root.commit(-1);
            }
        }
    }

    function toplevelFor(address: string): var {
        const a = address.replace(/^0x/, "");
        return Hyprland.toplevels.values.find(t => t.address.replace(/^0x/, "") === a) ?? null;
    }

    // ---------- window ----------

    screen: Quickshell.screens.find(s => s.name === root.screenName) ?? Quickshell.screens[0]
    visible: shown || panel.opacity > 0.01
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "island-panel-switcher"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        enabled: root.shown
        onClicked: root.close()
    }

    // keyboard (hidden field so typing filters)
    TextInput {
        id: filterInput
        visible: false
        focus: true
        onTextChanged: {
            root.filter = text;
            root.current = 0;
            if (text !== "")
                root.sticky = true;
        }
        Keys.onPressed: event => {
            mouse.rest();
            const k = event.key;
            const n = root.shownWindows.length;
            if (k === Qt.Key_Escape) {
                root.close();
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                root.commit(-1);
            } else if (k === Qt.Key_Tab || k === Qt.Key_Right) {
                root.move(1);
            } else if (k === Qt.Key_Backtab || k === Qt.Key_Left) {
                root.move(-1);
            } else if (k === Qt.Key_Down) {
                root.current = Math.min(n - 1, root.current + grid.perRow);
            } else if (k === Qt.Key_Up) {
                root.current = Math.max(0, root.current - grid.perRow);
            } else if (k === Qt.Key_Delete) {
                root.closeWindow(root.current);
            } else if (k >= Qt.Key_1 && k <= Qt.Key_9) {
                if (k - Qt.Key_1 < n)
                    root.commit(k - Qt.Key_1);
            } else {
                return;   // letters go into the filter
            }
            event.accepted = true;
        }
        Keys.onReleased: event => {
            if ((event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) && !root.sticky && root.shown)
                root.commit(-1);
        }
    }

    Rectangle {
        id: panel
        readonly property int cardW: 244
        readonly property int cardH: 182

        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.barTop + Theme.barHeight + 8 + (root.shown ? 0 : -10)
        width: Math.max(grid.width + 32, 420)
        height: content.implicitHeight + 28
        radius: 24
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }
        border.color: Theme.islandBorder
        border.width: 1
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.97
        transformOrigin: Item.Top

        layer.enabled: opacity < 0.999 || scale < 0.999
        layer.smooth: true
        Behavior on opacity { NumberAnimation { duration: root.shown ? 160 : 120; easing.type: root.shown ? Easing.OutCubic : Easing.InCubic } }
        Behavior on scale { NumberAnimation { duration: root.shown ? 200 : 120; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }
        Behavior on y { NumberAnimation { duration: root.shown ? 200 : 120; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }
        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        Column {
            id: content
            x: 16
            y: 14
            width: parent.width - 32
            spacing: 12

            // header: filter on the left, keys on the right
            Item {
                width: parent.width
                height: 22

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        code: 0xf002
                        size: 11
                        color: root.filter ? Theme.primary : Theme.faint
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.filter || "Type to find a window"
                        color: root.filter ? Theme.text : Theme.faint
                        strong: root.filter !== ""
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    visible: content.width > 560
                    Repeater {
                        model: [["Tab", "next"], ["1–9", "jump"], ["Del", "close"], ["Esc", "cancel"]]
                        Row {
                            required property var modelData
                            spacing: 5
                            Label { text: modelData[0]; strong: true; color: Theme.textDim; font.pixelSize: Theme.fontSmall }
                            Label { text: modelData[1]; color: Theme.faint; font.pixelSize: Theme.fontSmall }
                        }
                    }
                }
            }

            Label {
                visible: root.shownWindows.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 20
                bottomPadding: 20
                text: "No window matches “" + root.filter + "”"
                dim: true
            }

            Item {
                id: gridBox
                anchors.horizontalCenter: parent.horizontalCenter
                width: grid.width
                height: grid.height
                visible: root.shownWindows.length > 0

                Flow {
                    id: grid
                    readonly property int perRow: Math.max(1, Math.floor(((root.screen ? root.screen.width : 1920) - 160 + spacing) / (panel.cardW + spacing)))
                    width: Math.min(root.shownWindows.length, perRow) * (panel.cardW + spacing) - spacing
                    spacing: 10

                    Repeater {
                        id: cards
                        model: root.shownWindows

                        WindowCard {
                            required property var modelData
                            required property int index
                            width: panel.cardW
                            height: panel.cardH
                            win: modelData
                            number: index + 1
                            selected: root.current === index
                            live: root.shown
                            toplevel: root.toplevelFor(modelData.address)
                            onPicked: { root.commit(index); root._byKey = false; }
                            onCloseClicked: root.closeWindow(index)
                            onHoverAt: at => { if (mouse.moved(at)) root.current = index; }
                        }
                    }
                }

                // the frame that moves between cards
                Rectangle {
                    readonly property Item target: cards.count > root.current ? cards.itemAt(root.current) : null
                    visible: target !== null
                    x: target ? target.x - 3 : 0
                    y: target ? target.y - 3 : 0
                    width: panel.cardW + 6
                    height: panel.cardH + 6
                    radius: 17
                    color: "transparent"
                    border.color: Theme.text
                    border.width: 2
                    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
        }
    }
}
