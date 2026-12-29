// The search panel: drops from under the pill on the focused screen.
// Super tap or Super+R (Alt+R nested) opens it. Esc or a click outside closes.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs
import qs.components
import qs.services

PanelWindow {
    id: root

    property bool shown: false
    property string screenName: ""

    // see HomePanel: the focus grab starts a moment after opening
    property bool grabReady: false
    onShownChanged: {
        grabReady = false;
        if (shown)
            grabStart.restart();
    }
    Timer { id: grabStart; interval: 60; onTriggered: root.grabReady = root.shown }
    HyprlandFocusGrab {
        active: root.shown && root.grabReady
        windows: [root]
        onCleared: root.close()
    }

    // hover selects a row only once the mouse moved since the last key press
    MouseIntent { id: mouse }
    function hover(index: int, at: point): void {
        if (mouse.moved(at))
            list.currentIndex = index;
    }

    function open(text: string): void {
        mouse.rest();
        const m = Hyprland.focusedMonitor;
        screenName = m ? m.name : "";
        input.text = text || "";
        Launcher.query = input.text;
        Launcher.refresh();
        list.currentIndex = 0;
        shown = true;
        input.forceActiveFocus();
    }
    function close(): void { shown = false; }
    function enter(): void { choose(Launcher.results[list.currentIndex], false); }
    function toggle(): void { shown ? close() : open(""); }

    screen: Quickshell.screens.find(s => s.name === root.screenName) ?? Quickshell.screens[0]
    visible: shown || panel.opacity > 0.01
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "island-panel-search"
    // Exclusive only for the moment it takes to get the keyboard. Held any
    // longer, Hyprland can't focus the workspace you switch to, and closing
    // the panel would throw you back to the window on the old one.
    WlrLayershell.keyboardFocus: !shown ? WlrKeyboardFocus.None : grabReady ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive

    Connections {
        target: Panels
        function onOpened() { root.close(); }
    }

    Connections {
        target: Launcher
        function onCloseRequested() { root.close(); }
        function onOpenRequested(text) { root.open(text); }
        function onResultsChanged() {
            if (list.currentIndex >= Launcher.results.length)
                list.currentIndex = Math.max(0, Launcher.results.length - 1);
        }
    }

    // click outside the panel closes it
    MouseArea {
        anchors.fill: parent
        enabled: root.shown
        onClicked: root.close()
    }

    Rectangle {
        id: panel
        readonly property int rowH: 48

        width: 640
        height: col.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.barTop + Theme.barHeight + 8 + (root.shown ? 0 : -10)
        radius: 24
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }
        border.color: Theme.islandBorder
        border.width: 1
        clip: true
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.97
        transformOrigin: Item.Top

        layer.enabled: opacity < 0.999 || scale < 0.999
        layer.smooth: true
        Behavior on opacity { NumberAnimation { duration: root.shown ? Theme.panelInMs - 60 : Theme.panelOutMs; easing.type: root.shown ? Easing.OutCubic : Easing.InCubic } }
        Behavior on scale { NumberAnimation { duration: root.shown ? Theme.panelInMs : Theme.panelOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }
        Behavior on y { NumberAnimation { duration: root.shown ? Theme.panelInMs : Theme.panelOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InCubic } }
        Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        // swallow clicks so they don't reach the close area
        MouseArea { anchors.fill: parent }

        Column {
            id: col
            width: parent.width

            // ---- input ----
            Item {
                width: parent.width
                height: 58

                Icon {
                    id: glass
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    code: 0xf002
                    size: 15
                    color: Theme.textDim
                }
                TextInput {
                    id: input
                    anchors.left: glass.right
                    anchors.leftMargin: 14
                    anchors.right: esc.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.surface
                    font.family: Theme.font
                    font.pixelSize: 18
                    clip: true
                    focus: true
                    onTextChanged: {
                        mouse.rest();
                        Launcher.query = text;
                        list.currentIndex = 0;
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: "Search apps, files, maths, or type timer 10 min"
                        color: Theme.faint
                        font: input.font
                    }

                    Keys.onPressed: event => {
                        mouse.rest();
                        const n = Launcher.results.length;
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        if (event.key === Qt.Key_Escape) {
                            root.close();
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier) || ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J)) {
                            list.currentIndex = n ? (list.currentIndex + 1) % n : 0;
                        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K)) {
                            list.currentIndex = n ? (list.currentIndex - 1 + n) % n : 0;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.choose(Launcher.results[list.currentIndex], event.modifiers & Qt.ShiftModifier);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }
                }
                Rectangle {
                    id: esc
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: escText.implicitWidth + 14
                    height: 22
                    radius: 7
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                    Label {
                        id: escText
                        anchors.centerIn: parent
                        text: "esc"
                        dim: true
                        font.pixelSize: Theme.fontSmall
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                visible: Launcher.results.length > 0
                color: Theme.islandBorder
            }

            // ---- results ----
            ListView {
                id: list
                width: parent.width
                height: Math.min(contentHeight, 8 * panel.rowH + 96) + (count ? 12 : 0)
                topMargin: count ? 6 : 0
                bottomMargin: count ? 6 : 0
                clip: true
                model: Launcher.results
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 90
                highlightResizeDuration: 90
                highlight: Rectangle {
                    x: 8
                    width: list.width - 16
                    radius: 14
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09)
                }

                delegate: Loader {
                    id: row
                    required property var modelData
                    required property int index
                    width: list.width
                    sourceComponent: modelData.kind === "math" ? mathRow : plainRow

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hover(row.index, mapToItem(null, mouseX, mouseY))
                        onPositionChanged: root.hover(row.index, mapToItem(null, mouseX, mouseY))
                        onClicked: mouse => root.choose(row.modelData, mouse.modifiers & Qt.ShiftModifier)
                    }

                    Component {
                        id: plainRow
                        ResultRow {
                            item: row.modelData
                            selected: list.currentIndex === row.index
                            height: panel.rowH
                        }
                    }
                    Component {
                        id: mathRow
                        MathRow {
                            item: row.modelData
                            selected: list.currentIndex === row.index
                        }
                    }
                }
            }

            // ---- footer ----
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.islandBorder
            }
            Row {
                x: 20
                height: 34
                spacing: 16
                Repeater {
                    model: {
                        const cur = Launcher.results[list.currentIndex];
                        const keys = [["↑↓", "move"], ["↵", "choose"]];
                        if (cur && cur.kind === "file" && !cur.dir)
                            keys.push(["⇧↵", "open folder"]);
                        return keys;
                    }
                    Row {
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Label { text: modelData[0]; font.pixelSize: Theme.fontSmall; strong: true; color: Theme.textDim }
                        Label { text: modelData[1]; font.pixelSize: Theme.fontSmall; color: Theme.faint }
                    }
                }
            }
        }
    }

    function choose(item: var, alt: bool): void {
        if (!item)
            return;
        if (item.kind === "cmd" && item.action === "fill") {
            input.text = item.arg;
            input.cursorPosition = input.text.length;
            return;
        }
        Launcher.run(item, alt);
    }
}
