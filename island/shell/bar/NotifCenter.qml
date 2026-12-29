// Notification history, dropping from the right side of the bar.
// Clicking outside closes it.
import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Controls
import qs
import qs.components
import qs.services

PopupWindow {
    id: root
    property var bar

    property bool shown: false
    // Closing: click its button again, or click anywhere else (the bar,
    // another app, the desktop). The focus grab covers only the panel, so
    // any click outside it ends the grab; the button click that ended it
    // must not reopen it, hence closedAt.
    property real closedAt: 0
    function _justClosed(): bool { return Date.now() - closedAt < 400; }
    function toggle(): void {
        if (shown)
            shown = false;
        else if (!_justClosed())
            shown = true;
    }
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

    anchor.window: bar
    anchor.rect.x: bar ? bar.width - implicitWidth - Theme.edge : 0
    anchor.rect.y: Theme.barTop + Theme.barHeight + 6
    implicitWidth: 380
    implicitHeight: Math.min(560, Math.max(panel.fullHeight, panel.height))
    color: "transparent"
    visible: shown || panel.reveal > 0.001

    // close on a click anywhere else (works for IPC/keybind opens too,
    // unlike an xdg popup grab, which needs a click to start from)
    HyprlandFocusGrab {
        active: root.shown && root.grabReady
        windows: [root]
        onCleared: {
            root.closedAt = Date.now();
            root.shown = false;
        }
    }

    function ago(t: real): string {
        const s = Math.floor((Date.now() - t) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + " min";
        if (s < 86400) return Math.floor(s / 3600) + " h";
        return Math.floor(s / 86400) + " d";
    }
    // re-render relative times while open
    property int tick: 0
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.tick++ }

    // Esc closes it (the focus grab gives it the keyboard)
    Shortcut {
        sequence: "Escape"
        enabled: root.shown
        context: Qt.WindowShortcut
        onActivated: root.shown = false
    }

    Rectangle {
        id: panel
        // unfolds down from the bar like the other panels (see HomePanel)
        property real reveal: root.shown ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: root.shown ? Theme.unfoldInMs : Theme.unfoldOutMs; easing.type: root.shown ? Easing.OutQuint : Easing.InOutCubic } }
        readonly property real contentIn: Math.max(0, Math.min(1, (reveal - 0.3) / 0.7))
        readonly property real fullHeight: Math.min(560, col.implicitHeight + 28)
        width: parent.width
        height: Math.round(Theme.unfoldFrom + (fullHeight - Theme.unfoldFrom) * reveal)
        opacity: Math.min(1, reveal * 5)
        clip: true
        radius: 22
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.panelTop }
            GradientStop { position: 0.5; color: Theme.panelMid }
            GradientStop { position: 1; color: Theme.panelBottom }
        }
        border.color: Theme.islandBorder
        border.width: 1

        Column {
            id: col
            x: 14
            y: 14 - Math.round(10 * (1 - panel.contentIn))
            width: parent.width - 28
            spacing: 10
            opacity: panel.contentIn
            layer.enabled: opacity > 0 && opacity < 0.999
            layer.smooth: true

            // header
            Item {
                width: parent.width
                height: 26

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Notifications"
                    strong: true
                    font.pixelSize: 15
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Pill2 {
                        icon: Settings.dnd ? 0xf1f6 : 0xf0f3
                        text: Settings.dnd ? "Do not disturb" : "Alerts on"
                        active: Settings.dnd
                        onClicked: Notifs.toggleDnd()
                    }
                    Pill2 {
                        visible: Notifs.count > 0
                        icon: 0xf2ed // trash-can
                        text: "Clear"
                        onClicked: Notifs.clearAll()
                    }
                }
            }

            Label {
                visible: Notifs.count === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 18
                bottomPadding: 18
                text: "Nothing new"
                dim: true
            }

            ListView {
                id: list
                visible: Notifs.count > 0
                width: parent.width
                height: Math.min(contentHeight, 470)
                clip: true
                spacing: 8
                model: Notifs.history
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }

                delegate: Rectangle {
                    id: card
                    required property var modelData
                    width: list.width
                    height: body.implicitHeight + 20
                    radius: 14
                    color: cardArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09)
                                                  : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)

                    Row {
                        id: body
                        x: 10
                        y: 10
                        width: parent.width - 20
                        spacing: 10

                        AppIcon {
                            visible: !card.modelData.glyph
                            source: card.modelData.glyph ? "" : (card.modelData.image || card.modelData.icon)
                            size: 26
                        }
                        // Island's own and generic status icons
                        Rectangle {
                            visible: !!card.modelData.glyph
                            width: 26
                            height: 26
                            radius: 13
                            readonly property color c: card.modelData.urgency === "critical" ? Theme.danger
                                : card.modelData.accent ? card.modelData.accent : Theme.primary
                            color: Qt.rgba(c.r, c.g, c.b, 0.2)
                            Icon {
                                anchors.centerIn: parent
                                code: card.modelData.glyph || 0xf0f3
                                size: 11
                                color: parent.c
                            }
                        }
                        Column {
                            width: parent.width - 26 - 10 - 22
                            spacing: 2

                            Row {
                                spacing: 6
                                Label {
                                    text: card.modelData.app || "Notification"
                                    dim: true
                                    font.pixelSize: Theme.fontSmall
                                }
                                Label {
                                    text: root.tick >= 0 ? "· " + root.ago(card.modelData.time) : ""
                                    dim: true
                                    font.pixelSize: Theme.fontSmall
                                }
                                Label {
                                    visible: card.modelData.code !== ""
                                    text: "· code " + card.modelData.code
                                    color: Theme.primary
                                    font.pixelSize: Theme.fontSmall
                                }
                            }
                            Label {
                                width: parent.width
                                text: card.modelData.summary
                                textFormat: Text.PlainText
                                strong: true
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Label {
                                width: parent.width
                                visible: text !== ""
                                text: card.modelData.body
                                textFormat: Text.PlainText
                                dim: true
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }
                        IconButton {
                            code: 0xf00d
                            opacity: cardArea.containsMouse ? 1 : 0.4
                            onClicked: Notifs.dismiss(card.modelData)
                        }
                    }

                    MouseArea {
                        id: cardArea
                        anchors.fill: parent
                        anchors.rightMargin: 34
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Notifs.activate(card.modelData);
                            root.shown = false;
                        }
                    }
                }
            }
        }
    }

    // small rounded toggle used in the header
    component Pill2: Rectangle {
        id: p
        property int icon
        property string text
        property bool active: false
        signal clicked()

        width: r.implicitWidth + 16
        height: 24
        radius: 12
        color: active ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, pa.containsMouse ? 0.14 : 0.08)

        Row {
            id: r
            anchors.centerIn: parent
            spacing: 5
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                code: p.icon
                size: 10
                color: p.active ? Theme.surface : Theme.text
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: p.text
                font.pixelSize: Theme.fontSmall
                color: p.active ? Theme.surface : Theme.text
            }
        }
        MouseArea {
            id: pa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: p.clicked()
        }
    }
}
