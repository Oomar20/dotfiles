import QtQuick
import qs
import qs.components
import qs.services

Row {
    property bool hovered
    spacing: 8

    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatDateTime(Clock.date, "ddd d")
        dim: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatDateTime(Clock.date, Settings.clock24h ? "hh:mm" : "h:mm AP")
        strong: true
        tabular: true
    }
}
