// A login code from a notification: the digits, where it came from, a
// countdown ring, and a copy button. Clicking anywhere copies.
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: v
    property bool hovered
    readonly property var c: Notifs.code
    readonly property bool copied: c !== null && c.copied
    readonly property color tint: copied ? Qt.rgba(0.2, 0.75, 0.4, 0.22) : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)

    // "482913" -> "482 913"; "12345678" -> "1234 5678"
    function spaced(s: string): string {
        if (!s) return "";
        const g = s.length % 3 === 0 ? 3 : 4;
        return s.match(new RegExp(".{1," + g + "}", "g")).join(" ");
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        spacing: 10

        // key in a ring that empties as the code ages
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22

            Canvas {
                id: ring
                anchors.fill: parent
                property real frac: 1
                onFracChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.lineWidth = 2;
                    ctx.strokeStyle = Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25);
                    ctx.beginPath();
                    ctx.arc(11, 11, 10, 0, 2 * Math.PI);
                    ctx.stroke();
                    ctx.strokeStyle = Theme.primary;
                    ctx.beginPath();
                    ctx.arc(11, 11, 10, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac);
                    ctx.stroke();
                }
                Timer {
                    interval: 500
                    repeat: true
                    running: v.c !== null
                    triggeredOnStart: true
                    onTriggered: ring.frac = v.c ? Math.max(0, 1 - (Date.now() - v.c.time) / Notifs.codeLifeMs) : 0
                }
            }
            Icon {
                anchors.centerIn: parent
                code: 0xf084 // key
                size: 10
                color: Theme.primary
            }
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: v.c ? v.spaced(v.c.code) : ""
            strong: true
            tabular: true
            font.pixelSize: 16
            font.letterSpacing: 1.5
        }
        BarLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: v.c ? v.c.app : ""
            dim: true
            small: true
            visible: text !== "" && !v.copied
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: copyRow.implicitWidth + 18
            height: 22
            radius: 11
            color: v.copied ? "#2fb36a" : Theme.primary

            Row {
                id: copyRow
                anchors.centerIn: parent
                spacing: 5
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    code: v.copied ? 0xf00c : 0xf0c5 // check / copy
                    size: 10
                    color: v.copied ? "white" : Theme.surface
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: v.copied ? "Copied" : "Copy"
                    strong: true
                    font.pixelSize: Theme.fontSmall
                    color: v.copied ? "white" : Theme.surface
                }
            }
        }
    }

    MouseArea {
        anchors.fill: row
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => m.button === Qt.RightButton ? Notifs.dismissCode() : Notifs.copyCode()
    }
}
