// Volume / brightness / mic readout.
import QtQuick
import qs
import qs.components
import qs.services

Row {
    property bool hovered
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        code: Osd.kind === "app" ? (Osd.muted ? 0xf6a9 : 0xf028)
            : Osd.kind === "brightness" ? 0xf185
            : Osd.kind === "mic" ? (Osd.muted ? 0xf131 : 0xf130)
            : (Osd.muted || Osd.value === 0) ? 0xf6a9 : Osd.value < 0.4 ? 0xf027 : 0xf028
        color: Osd.kind === "app" && Osd.muted ? Theme.danger : Osd.muted ? Theme.textDim : Theme.text
    }
    MiniBar {
        anchors.verticalCenter: parent.verticalCenter
        visible: Osd.kind !== "mic" && Osd.kind !== "app"
        width: 120
        height: 5
        radius: 2.5
        value: Osd.muted ? 0 : Osd.value
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Osd.kind === "mic" || Osd.kind === "app" ? Math.min(Math.ceil(implicitWidth), 300) : Math.max(42, Math.ceil(implicitWidth))
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideMiddle
        text: Osd.kind === "app" ? Osd.label + (Osd.muted ? " muted" : " unmuted")
            : Osd.kind === "mic" ? (Osd.muted ? "Microphone off" : "Microphone on")
            : Osd.muted ? "Muted" : Math.round(Osd.value * 100) + "%"
        strong: true
        tabular: true
    }
}
