// Quick controls: opens from the status island on the right of the bar.
// Wi-Fi and Bluetooth (with lists), brightness and volume, battery and power
// saver, mic / snip / night light / output / lock, and tray icons.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import qs
import qs.components
import qs.services

PanelWindow {
    id: root
    required property var bar

    property bool shown: false
    property string open: ""          // "", "wifi", "bt", "output"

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
        function onOpened(who) { if (who !== root && root.shown) root.hide(); }
    }

    function toggle(): void {
        if (shown)
            hide();
        else if (!_justClosed())
            shown = true;
    }
    // from IPC: toggle, or open straight to a list
    function openAt(section: string): void {
        if (shown && (!section || open === section)) {
            hide();
            return;
        }
        shown = true;
        open = section;
    }
    function hide(): void {
        shown = false;
        open = "";
    }

    screen: bar.screen
    anchors.top: true
    anchors.right: true
    margins.top: Theme.barTop + Theme.barHeight + 6
    margins.right: Theme.edge
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 380
    // resized once per change, not every frame of the height animation:
    // right away when growing, after the animation when shrinking
    implicitHeight: Math.max(col.implicitHeight + 32, panel.height) + 10
    color: "transparent"
    // always mapped so opening starts on the first frame (see HomePanel)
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
    WlrLayershell.namespace: "island-panel-quick"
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
        active: root.shown && root.grabReady
        windows: [root]
        onCleared: {
            root.closedAt = Date.now();
            root.hide();
        }
    }

    property bool hasFace: false
    Process {
        running: true
        command: ["test", "-f", Quickshell.env("HOME") + "/.face"]
        onExited: code => root.hasFace = code === 0
    }

    readonly property var wifiDev: Net.wifi
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btConnected: adapter ? adapter.devices.values.filter(d => d.connected) : []

    // scan only while the lists are open
    Binding { target: root.wifiDev; property: "scannerEnabled"; value: true; when: root.open === "wifi" && root.wifiDev !== null }
    Binding { target: root.adapter; property: "discovering"; value: true; when: root.open === "bt" && root.adapter !== null && root.adapter.enabled }

    PwObjectTracker { objects: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream) }

    Rectangle {
        id: panel
        // 0 closed .. 1 open. The panel unfolds down from the bar at full
        // opacity, so Hyprland's blur grows with its shape instead of
        // switching on halfway through a fade; the content follows a beat later.
        property real reveal: root.shown ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: root.shown ? Theme.unfoldInMs : Theme.unfoldOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InOutCubic } }
        readonly property real contentIn: Math.max(0, Math.min(1, (reveal - 0.3) / 0.7))
        // content changes (a list opening) ease too
        property real fullHeight: col.implicitHeight + 32
        Behavior on fullHeight { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
        width: parent.width
        height: Math.round(Theme.unfoldFrom + (fullHeight - Theme.unfoldFrom) * reveal)
        y: Math.round(-8 * (1 - reveal))
        radius: 26
        opacity: Math.min(1, reveal * 5)
        border.color: Theme.islandBorder
        border.width: 1
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }
        clip: true

        Keys.onEscapePressed: root.hide()

        Column {
            id: col
            x: 16
            y: 16 - Math.round(10 * (1 - panel.contentIn))
            width: parent.width - 32
            spacing: 12
            opacity: panel.contentIn
            layer.enabled: opacity > 0 && opacity < 0.999
            layer.smooth: true

            // ---- header ----
            Item {
                width: parent.width
                height: 40

                ClippingRectangle {
                    id: avatar
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    height: 38
                    radius: 19
                    color: Theme.primary
                    Image {
                        id: face
                        anchors.fill: parent
                        source: root.hasFace ? "file://" + Quickshell.env("HOME") + "/.face" : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(76, 76)
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: face.status !== Image.Ready
                        text: (Settings.name || Quickshell.env("USER")).charAt(0).toUpperCase()
                        strong: true
                        color: Theme.surface
                        font.pixelSize: 16
                    }
                }
                Column {
                    anchors.left: avatar.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: Settings.name || Quickshell.env("USER"); strong: true }
                    Label { text: Qt.formatDate(Clock.date, "dddd, MMMM d"); dim: true; font.pixelSize: Theme.fontSmall }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    HeaderButton {
                        icon: Settings.dnd ? 0xf1f6 : 0xf0f3
                        on: Settings.dnd
                        onClicked: Notifs.toggleDnd()
                    }
                    HeaderButton {
                        icon: 0xf013
                        onClicked: {
                            root.hide();
                            Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.local/state/island/settings.json"]);
                        }
                    }
                }
            }

            // ---- Wi-Fi and Bluetooth ----
            Row {
                width: parent.width
                spacing: 10
                BigTile {
                    width: (parent.width - 10) / 2
                    icon: Net.wired ? 0xf796 : 0xf1eb
                    title: Net.wired ? "Wired" : "Wi-Fi"
                    detail: Net.wired ? "Connected" : !Networking.wifiEnabled ? "Off" : Net.wifiNet ? Net.wifiNet.name : "Not connected"
                    on: Net.wired || Networking.wifiEnabled
                    expanded: root.open === "wifi"
                    onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                    onExpand: root.open = root.open === "wifi" ? "" : "wifi"
                }
                BigTile {
                    width: (parent.width - 10) / 2
                    icon: 0xf293
                    title: "Bluetooth"
                    detail: !root.adapter ? "Unavailable" : !root.adapter.enabled ? "Off"
                        : root.btConnected.length ? root.btConnected.map(d => d.name).join(", ") : "On"
                    on: root.adapter !== null && root.adapter.enabled
                    expanded: root.open === "bt"
                    onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
                    onExpand: root.open = root.open === "bt" ? "" : "bt"
                }
            }

            WifiList {
                width: parent.width
                visible: root.open === "wifi"
                device: root.wifiDev
            }
            BluetoothList {
                width: parent.width
                visible: root.open === "bt"
                adapter: root.adapter
            }

            // ---- sliders ----
            Slider {
                width: parent.width
                visible: Controls.hasBrightness
                icon: 0xf185
                accent: Theme.tertiary
                value: Controls.brightness
                onMoved: v => Controls.setBrightness(v)
            }
            Slider {
                width: parent.width
                icon: Audio.muted || Audio.volume === 0 ? 0xf6a9 : Audio.volume < 0.4 ? 0xf027 : 0xf028
                value: Audio.volume
                muted: Audio.muted
                onMoved: v => Audio.setVolume(v)
                onIconClicked: Audio.toggleMute()
            }

            // ---- battery ----
            Card {
                width: parent.width
                height: 74
                visible: Controls.hasBattery

                Column {
                    x: 16
                    y: 12
                    width: parent.width - 32 - saver.width - 10
                    spacing: 6
                    Row {
                        spacing: 8
                        Label { text: Math.round(Controls.batPct) + "%"; strong: true; font.pixelSize: 18; tabular: true }
                        Label { anchors.baseline: parent.children[0].baseline; text: Controls.batTime; dim: true; font.pixelSize: Theme.fontSmall }
                    }
                    Rectangle {
                        width: parent.width
                        height: 8
                        radius: 4
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        Rectangle {
                            width: parent.width * Controls.batPct / 100
                            height: parent.height
                            radius: 4
                            color: Controls.batPct <= 15 && !Controls.charging ? Theme.danger : Controls.charging ? Theme.primary : Theme.text
                        }
                    }
                }
                Rectangle {
                    id: saver
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: saverRow.implicitWidth + 22
                    height: 34
                    radius: 17
                    color: Controls.saver ? Theme.tertiary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, saverArea.containsMouse ? 0.13 : 0.08)
                    Row {
                        id: saverRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf06c; size: 11; color: Controls.saver ? Theme.surface : Theme.text }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Saver"; strong: true; color: Controls.saver ? Theme.surface : Theme.text }
                    }
                    MouseArea { id: saverArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Controls.toggleSaver() }
                }
            }

            // ---- buttons ----
            Row {
                width: parent.width
                readonly property real w: width / 5
                RoundButton { width: parent.w; icon: Audio.micMuted ? 0xf131 : 0xf130; label: "Mic"; on: Audio.micMuted; onColor: Theme.danger; onClicked: Audio.toggleMicMute() }
                RoundButton { width: parent.w; icon: 0xf0c4; label: "Snip"; onClicked: { root.hide(); Controls.snip(); } }
                RoundButton { width: parent.w; icon: 0xf186; label: "Night"; on: Controls.night; onColor: Theme.timer; onClicked: Controls.night = !Controls.night }
                RoundButton { width: parent.w; icon: 0xf028; label: "Output"; on: root.open === "output"; onClicked: root.open = root.open === "output" ? "" : "output" }
                RoundButton { width: parent.w; icon: 0xf023; label: "Lock"; onClicked: { root.hide(); Controls.lock(); } }
            }

            // output devices
            Column {
                width: parent.width
                visible: root.open === "output"
                spacing: 2
                Repeater {
                    model: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
                    ListRow {
                        required property var modelData
                        width: parent.width
                        icon: /hdmi|displayport/i.test(modelData.description) ? 0xf26c : /headphone|headset|buds|pods/i.test(modelData.description) ? 0xf025 : 0xf028
                        text: modelData.description || modelData.nickname || modelData.name
                        checked: Pipewire.defaultAudioSink === modelData
                        onClicked: Pipewire.preferredDefaultAudioSink = modelData
                    }
                }
            }

            // ---- tray ----
            Flow {
                width: parent.width
                spacing: 6
                visible: SystemTray.items.values.length > 0
                Repeater {
                    model: SystemTray.items.values
                    Rectangle {
                        id: trayItem
                        required property var modelData
                        width: 34
                        height: 34
                        radius: 10
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, trayArea.containsMouse ? 0.12 : 0.06)
                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 18
                            source: trayItem.modelData.icon
                        }
                        MouseArea {
                            id: trayArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                const it = trayItem.modelData;
                                if (mouse.button === Qt.MiddleButton)
                                    it.secondaryActivate();
                                else if (mouse.button === Qt.RightButton || it.onlyMenu) {
                                    const p = trayItem.mapToItem(null, 0, trayItem.height + 4);
                                    it.display(root, p.x, p.y);
                                } else
                                    it.activate();
                            }
                        }
                    }
                }
            }
        }
    }

    component HeaderButton: Rectangle {
        id: hb
        property int icon
        property bool on: false
        signal clicked()
        width: 34
        height: 34
        radius: 17
        color: on ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, hbArea.containsMouse ? 0.13 : 0.07)
        Icon { anchors.centerIn: parent; code: hb.icon; size: 12; color: hb.on ? Theme.surface : Theme.text }
        MouseArea { id: hbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: hb.clicked() }
    }
}
