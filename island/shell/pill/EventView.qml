// An event about to start: calendar icon, title, "In 12 min", its time.
// Click opens the Meet link or the event; right-click hides it.
import QtQuick
import qs
import qs.components
import qs.services

Row {
    id: v
    property bool hovered
    readonly property var ev: Agenda.soon
    readonly property color tint: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.2)
    readonly property int mins: ev ? Math.ceil((ev.start - Date.now() + (Agenda._tick * 0)) / 60000) : 0
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: v.ev && v.ev.meet ? 0xf03d : 0xf133 // video / calendar
        color: Theme.tertiary
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), 260)
        elide: Text.ElideRight
        text: v.ev ? v.ev.title : ""
        textFormat: Text.PlainText
        strong: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: v.mins > 0 ? "In " + v.mins + " min" : "Now"
        color: Theme.tertiary
        strong: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: v.ev ? Qt.formatTime(new Date(v.ev.start), Settings.clock24h ? "HH:mm" : "h:mm AP") : ""
        dim: true
        tabular: true
    }
    IconButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: v.hovered
        code: 0xf00d
        onClicked: Agenda.dismissSoon()
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onTapped: (point, button) => button === Qt.RightButton ? Agenda.dismissSoon() : Agenda.openEvent(v.ev)
    }
}
