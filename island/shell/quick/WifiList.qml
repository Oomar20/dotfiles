// Networks: click a known or open one to join; a secured new one asks for
// its password inline. Click the connected one to disconnect.
import Quickshell.Networking
import QtQuick
import qs
import qs.components

Column {
    id: root
    property var device: null
    property string askFor: ""        // network name waiting for a password
    property string failed: ""
    spacing: 2

    readonly property var networks: {
        if (!device)
            return [];
        const seen = {};
        return device.networks.values
            .filter(n => n.name && !seen[n.name] && (seen[n.name] = true))
            .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
            .slice(0, 8);
    }

    Label {
        visible: root.networks.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        topPadding: 8
        bottomPadding: 8
        text: Networking.wifiEnabled ? "Looking for networks…" : "Wi-Fi is off"
        dim: true
    }

    Repeater {
        model: root.networks
        Column {
            id: net
            required property var modelData
            readonly property bool secured: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
            width: root.width

            Connections {
                target: net.modelData
                function onConnectionFailed(reason) {
                    root.failed = net.modelData.name;
                    if (net.secured)
                        root.askFor = net.modelData.name;
                }
            }

            ListRow {
                width: parent.width
                readonly property real s: net.modelData.signalStrength > 1 ? net.modelData.signalStrength / 100 : net.modelData.signalStrength
                icon: 0xf1eb
                opacity: 0.5 + 0.5 * s
                text: net.modelData.name
                detail: net.modelData.connected ? "Connected" : root.failed === net.modelData.name ? "Couldn't connect" : net.modelData.known ? "Saved" : ""
                checked: net.modelData.connected
                busy: net.modelData.stateChanging
                trailing: net.secured ? 0xf023 : 0
                onClicked: {
                    root.failed = "";
                    if (net.modelData.connected)
                        net.modelData.disconnect();
                    else if (net.modelData.known || !net.secured)
                        net.modelData.connect();
                    else
                        root.askFor = root.askFor === net.modelData.name ? "" : net.modelData.name;
                }
            }

            // password
            Rectangle {
                visible: root.askFor === net.modelData.name
                width: parent.width
                height: 38
                radius: 12
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.5)
                onVisibleChanged: if (visible) pw.forceActiveFocus()

                TextInput {
                    id: pw
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: join.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    echoMode: TextInput.Password
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    clip: true
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pw.text === ""
                        text: "Password for " + net.modelData.name
                        color: Theme.faint
                        font: pw.font
                    }
                    function join(): void {
                        if (text.length < 8)
                            return;
                        net.modelData.connectWithPsk(text);
                        text = "";
                        root.askFor = "";
                    }
                    Keys.onReturnPressed: join()
                    Keys.onEnterPressed: join()
                    Keys.onEscapePressed: root.askFor = ""
                }
                Label {
                    id: join
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Join"
                    strong: true
                    color: pw.text.length >= 8 ? Theme.primary : Theme.faint
                    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: pw.join() }
                }
            }
        }
    }
}
