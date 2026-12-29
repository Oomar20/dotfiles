// A rounded, faintly lit card used inside panels.
import QtQuick
import qs

Rectangle {
    property bool lit: false
    radius: 18
    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, lit ? 0.1 : 0.055)
    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }
}
