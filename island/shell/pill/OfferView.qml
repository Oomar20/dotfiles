// Someone wants to send files here: who, what, and Accept / Decline. Stays
// until it's answered or the sender gives up.
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: v
    property bool hovered
    readonly property bool expanded: true
    readonly property var o: Transfers.offer ?? Transfers.lastOffer
    readonly property color accent: Theme.primary
    readonly property color tint: Qt.rgba(accent.r, accent.g, accent.b, 0.1)
    readonly property string what: o ? Transfers.what(o.kinds, o.count) : ""
    readonly property string title: !o ? "" : o.count === 1 ? Transfers.baseName(o.names[0]) : what

    // a notification under the request waits instead of running out unseen
    Component.onCompleted: Notifs.hold = true
    Component.onDestruction: Notifs.hold = false

    // wider than a notification: the buttons are always there
    readonly property int textRoom: Theme.pillTallWidth + 80 - Theme.pad * 2 - 46 - 12 - 14 - buttons.implicitWidth
    readonly property int textWidth: Math.max(110, Math.min(textRoom, Math.ceil(Math.max(who.implicitWidth, name.implicitWidth, info.implicitWidth))))
    implicitWidth: 46 + 12 + textWidth + 14 + buttons.implicitWidth
    implicitHeight: 58

    component Choice: Rectangle {
        id: b
        property alias text: label.text
        property bool main: false
        signal clicked()
        implicitWidth: label.width + 26
        implicitHeight: 30
        radius: 15
        color: main ? (area.containsMouse ? Qt.lighter(Theme.primary, 1.12) : Theme.primary)
            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.18 : 0.1)
        Behavior on color { ColorAnimation { duration: 120 } }
        Label {
            id: label
            anchors.centerIn: parent
            strong: true
            color: b.main ? Theme.surface : Theme.text
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
    }

    Rectangle {
        id: iconBox
        anchors.verticalCenter: parent.verticalCenter
        width: 46
        height: 46
        radius: 14
        color: Qt.rgba(v.accent.r, v.accent.g, v.accent.b, 0.2)
        Icon {
            anchors.centerIn: parent
            code: Transfers.deviceIcon(v.o ? v.o.device : "")
            size: 20
            color: v.accent
        }
    }

    Column {
        anchors.left: iconBox.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: v.textWidth
        spacing: 1
        Label {
            id: who
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: v.o ? v.o.sender : ""
            font.pixelSize: Theme.fontSmall
            strong: true
            color: v.accent
        }
        Label {
            id: name
            width: parent.width
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
            text: v.title
            strong: true
            font.pixelSize: Theme.fontSize + 2
        }
        Label {
            id: info
            width: parent.width
            elide: Text.ElideRight
            text: v.o ? (v.o.count === 1 ? v.what.replace(/^1 /, "").replace(/^./, c => c.toUpperCase()) + " · " : "") + Transfers.size(v.o.size) : ""
            dim: true
        }
    }

    Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Choice { text: "Decline"; onClicked: Transfers.decline() }
        Choice { text: "Accept"; main: true; onClicked: Transfers.accept() }
    }
}
