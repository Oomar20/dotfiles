// A notification: a large card (big icon, app, title, text) until it ends.
// Toasts (charger, Wi-Fi…) are one line: icon, title, text. Bursts from one app read
// "3 new", others waiting show "+2". Hover: up to two of the app's actions
// and ×. Click opens it, right-click dismisses.
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: v
    property bool hovered
    property bool compact: false        // the overlay above fullscreen windows
    readonly property bool expanded: Notifs.expanded
    // kept while the pill fades out, so the text doesn't vanish first
    readonly property var entry: Notifs.latest ?? Notifs.recent
    readonly property bool critical: !!entry && entry.urgency === "critical"
    readonly property color accent: critical ? Theme.danger : entry && entry.accent ? entry.accent : Theme.primary
    readonly property color tint: critical ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.24)
        : expanded || (entry && entry.kind === "summary") ? Qt.rgba(accent.r, accent.g, accent.b, 0.1)
        : Qt.rgba(0, 0, 0, 0)
    readonly property real progress: entry ? entry.progress : -1
    readonly property color progressColor: Theme.primary
    readonly property string title: entry ? (entry.summary || entry.app) : ""
    readonly property string body: entry ? entry.body.replace(/<[^>]+>/g, "").replace(/\s+/g, " ").trim() : ""
    onHoveredChanged: Notifs.hold = hovered
    Component.onDestruction: Notifs.hold = false

    // the card is as wide as its text needs (no empty space), within limits;
    // without a body line it's shorter too
    readonly property real textWidth: Math.max(appLabel.implicitWidth + 6 + meta.implicitWidth,
        cardTitle.implicitWidth, body !== "" ? cardBody.implicitWidth : 0)
    readonly property int cardWidth: Math.round(Math.max(150, Math.min(Theme.pillTallWidth - Theme.pad * 2,
        46 + 12 + Math.ceil(textWidth) + 4 + (cardActions.visible ? cardActions.implicitWidth + 8 : 0))))
    readonly property int cardHeight: body !== "" ? 58 : 46
    implicitWidth: expanded ? cardWidth : row.implicitWidth
    implicitHeight: expanded ? cardHeight : row.implicitHeight

    // ---- the app's own buttons and ×, shared by both layouts
    component Actions: Row {
        spacing: 6
        Repeater {
            model: v.hovered && v.entry ? v.entry.actions : []
            Rectangle {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(Math.ceil(act.implicitWidth), 110) + 16
                height: 22
                radius: 11
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, actArea.containsMouse ? 0.18 : 0.1)
                Behavior on color { ColorAnimation { duration: 120 } }
                Label {
                    id: act
                    anchors.centerIn: parent
                    width: Math.min(Math.ceil(implicitWidth), 110)
                    elide: Text.ElideRight
                    text: parent.modelData.text
                    font.pixelSize: Theme.fontSmall
                    strong: true
                }
                MouseArea {
                    id: actArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifs.invokeAction(v.entry, parent.modelData.id)
                }
            }
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: v.hovered
            code: 0xf00d
            onClicked: Notifs.dismissLatest()
        }
    }

    // ---- one line
    Row {
        id: row
        spacing: 9
        opacity: v.expanded ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            AppIcon {
                anchors.fill: parent
                visible: !!v.entry && !v.entry.glyph
                source: v.entry && !v.entry.glyph ? (v.entry.image || v.entry.icon) : ""
                size: 18
            }
            Rectangle {
                anchors.fill: parent
                visible: !!v.entry && !!v.entry.glyph
                radius: width / 2
                color: Qt.rgba(v.accent.r, v.accent.g, v.accent.b, 0.2)
                Icon {
                    anchors.centerIn: parent
                    code: v.entry && v.entry.glyph ? v.entry.glyph : 0xf0f3
                    size: 9
                    color: v.accent
                }
            }
        }
        BarLabel {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Math.ceil(implicitWidth), v.compact ? 150 : 180)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: v.title
            strong: true
            color: v.critical ? Theme.danger : Theme.text
        }
        BarLabel {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Math.ceil(implicitWidth), v.compact ? 200 : 260)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: v.body
            dim: true
            visible: text !== ""
        }
        BarLabel {
            anchors.verticalCenter: parent.verticalCenter
            visible: !!v.entry && v.entry.count > 1
            text: v.entry ? "· " + v.entry.count + " new" : ""
            dim: true
            small: true
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: Notifs.waiting > 0 && !v.hovered
            width: Math.ceil(more.implicitWidth) + 12
            height: 18
            radius: 9
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
            BarLabel {
                id: more
                anchors.centerIn: parent
                text: "+" + Notifs.waiting
                small: true
                strong: true
                dim: true
            }
        }
        Actions { anchors.verticalCenter: parent.verticalCenter }
    }

    // ---- large: icon, app · now, title, text
    Item {
        id: card
        width: v.cardWidth
        height: v.cardHeight
        anchors.verticalCenter: parent.verticalCenter
        opacity: v.expanded ? 1 : 0
        visible: opacity > 0
        scale: v.expanded ? 1 : 0.94
        layer.enabled: scale < 0.999
        layer.smooth: true
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

        Rectangle {
            id: iconBox
            anchors.verticalCenter: parent.verticalCenter
            width: 46
            height: 46
            radius: 14
            color: Qt.rgba(v.accent.r, v.accent.g, v.accent.b, v.entry && v.entry.glyph ? 0.2 : 0.08)
            AppIcon {
                anchors.centerIn: parent
                visible: !!v.entry && !v.entry.glyph
                source: v.entry && !v.entry.glyph ? (v.entry.image || v.entry.icon) : ""
                size: 34
            }
            Icon {
                anchors.centerIn: parent
                visible: !!v.entry && !!v.entry.glyph
                code: v.entry && v.entry.glyph ? v.entry.glyph : 0xf0f3
                size: 18
                color: v.accent
            }
        }

        Column {
            anchors.left: iconBox.right
            anchors.leftMargin: 12
            anchors.right: cardActions.visible ? cardActions.left : parent.right
            anchors.rightMargin: cardActions.visible ? 8 : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Row {
                width: parent.width
                spacing: 6
                Label {
                    id: appLabel
                    width: Math.min(Math.ceil(implicitWidth), parent.width - meta.width - 6)
                    elide: Text.ElideRight
                    text: !v.entry ? "" : v.entry.kind === "summary" ? "Notifications" : (v.entry.app || "Island")
                    font.pixelSize: Theme.fontSmall
                    strong: true
                    color: v.accent
                }
                Label {
                    id: meta
                    text: "now" + (v.entry && v.entry.count > 1 ? " · " + v.entry.count + " new" : "")
                        + (Notifs.waiting > 0 ? " · +" + Notifs.waiting + " more" : "")
                    font.pixelSize: Theme.fontSmall
                    dim: true
                }
            }
            Label {
                id: cardTitle
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: v.title
                strong: true
                font.pixelSize: Theme.fontSize + 2
                color: v.critical ? Theme.danger : Theme.text
            }
            Label {
                id: cardBody
                width: parent.width
                visible: text !== ""
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: v.body
                dim: true
            }
        }

        Actions {
            id: cardActions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: v.hovered
        }
    }

    // under the content, so the buttons take their own clicks
    MouseArea {
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (!v.entry)
                return;
            if (m.button === Qt.RightButton)
                Notifs.dismissLatest();
            else
                Notifs.activate(v.entry);
        }
    }
}
