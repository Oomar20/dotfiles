// Icon + value (+ optional extra items) inside an island; clickable and scrollable.
import QtQuick
import qs

Item {
    id: root
    property alias icon: ic.code
    property alias iconColor: ic.color
    property alias text: val.text
    property alias textColor: val.color
    property string sub: ""
    default property alias extra: extraRow.data
    signal clicked(var mouse)
    signal scrolled(int dy)

    implicitWidth: row.implicitWidth
    implicitHeight: Theme.barHeight

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Icon {
            id: ic
            anchors.verticalCenter: parent.verticalCenter
            size: 12
        }
        BarLabel {
            id: val
            anchors.verticalCenter: parent.verticalCenter
            tabular: true
            visible: text !== ""
        }
        BarLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: root.sub
            dim: true
            tabular: /\d/.test(text)    // a place name is words
            small: true
            visible: text !== ""
        }
        Row {
            id: extraRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => root.clicked(m)
        onWheel: w => root.scrolled(w.angleDelta.y)
    }
}
