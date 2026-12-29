import QtQuick
import qs
import qs.components
import qs.services

Island {
    id: root
    property bool shown: false

    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.85
    visible: opacity > 0.01
    layer.enabled: scale < 0.999
    layer.smooth: true
    Behavior on opacity { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutBack } }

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
