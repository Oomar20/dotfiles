// A Bluetooth device connected: icon, name, battery ring.
import QtQuick
import QtQuick.Shapes
import qs
import qs.components
import qs.services

Row {
    id: v
    property bool hovered
    readonly property var d: Devices.current
    readonly property real battery: d ? d.battery : -1
    readonly property color accent: d && d.low ? Theme.danger : "#8ab4f8"
    spacing: 10

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: v.d ? v.d.icon : 0xf293
        color: v.accent
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), 220)
        elide: Text.ElideRight
        text: v.d ? v.d.name : ""
        textFormat: Text.PlainText
        strong: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: v.d && v.d.low ? "Low battery" : "Connected"
        dim: !(v.d && v.d.low)
        color: v.d && v.d.low ? Theme.danger : Theme.textDim
    }
    // battery ring
    Item {
        anchors.verticalCenter: parent.verticalCenter
        visible: v.battery >= 0
        width: 22
        height: 22
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                strokeWidth: 2.5
                fillColor: "transparent"
                PathAngleArc { centerX: 11; centerY: 11; radiusX: 9; radiusY: 9; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: v.battery < 0.2 ? Theme.danger : v.accent
                strokeWidth: 2.5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 11; centerY: 11; radiusX: 9; radiusY: 9; startAngle: -90; sweepAngle: 360 * Math.max(0, v.battery) }
            }
        }
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        visible: v.battery >= 0
        text: Math.round(v.battery * 100) + "%"
        tabular: true
    }
}
