// Vertical bars with labels under them; `values` and `labels` line up.
// Hovering a bar shows a small card above it with that bar's `tips` entry:
// a string, or { title, detail }.
import QtQuick
import qs
import qs.components

Item {
    id: root
    property var values: []
    property var labels: []
    property int highlight: -1          // index drawn in the accent colour
    property color accent: Theme.primary
    property int barHeight: 56
    property var tips: []
    readonly property real peak: Math.max(1, ...values)
    property int hovered: -1            // the bar under the mouse
    // which bar the card is about: follows the mouse but lets go a moment
    // later, so crossing the gaps between bars doesn't make it flicker
    property int active: -1
    property int last: -1               // keeps the card's text while it fades out
    onHoveredChanged: {
        if (hovered >= 0) {
            leave.stop();
            active = hovered;
            last = hovered;
        } else {
            leave.restart();
        }
    }
    Timer {
        id: leave
        interval: 180
        onTriggered: root.active = -1
    }
    function barHeightAt(i: int): real {
        return Math.max(3, barHeight * (values[i] || 0) / peak);
    }
    width: parent ? parent.width : 300
    implicitHeight: barHeight + (labels.length ? 18 : 0)

    Row {
        id: row
        width: parent.width
        height: root.barHeight
        spacing: root.values.length > 16 ? 2 : 6
        Repeater {
            model: root.values.length
            Item {
                id: col
                required property int index
                width: (row.width - row.spacing * (root.values.length - 1)) / root.values.length
                height: row.height
                HoverHandler {
                    onHoveredChanged: {
                        if (hovered)
                            root.hovered = col.index;
                        else if (root.hovered === col.index)
                            root.hovered = -1;
                    }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: root.barHeightAt(col.index)
                    radius: Math.min(4, width / 2)
                    color: col.index === root.highlight || col.index === root.active ? root.accent
                        : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, root.active >= 0 ? 0.22 : 0.35)
                    Behavior on color { ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    // ---- hover card ----
    Rectangle {
        id: tip
        readonly property var entry: root.last >= 0 ? root.tips[root.last] : null
        readonly property string title: entry === null || entry === undefined ? "" : typeof entry === "string" ? entry : entry.title || ""
        readonly property string detail: entry && typeof entry !== "string" ? entry.detail || "" : ""
        readonly property real barW: (row.width - row.spacing * (root.values.length - 1)) / Math.max(1, root.values.length)
        readonly property real barX: root.last >= 0 ? root.last * (barW + row.spacing) : 0
        readonly property bool shown: root.active >= 0 && title !== ""
        // slides and resizes only once fully on screen; while it fades in it
        // takes its place and size at once, so the text never spills out
        readonly property bool moving: opacity > 0.99

        z: 10
        width: Math.max(tipTitle.implicitWidth, tipDetail.visible ? tipDetail.implicitWidth : 0) + 22
        height: tipCol.implicitHeight + 14
        radius: 11
        x: Math.max(0, Math.min(root.width - width, barX + barW / 2 - width / 2))
        y: root.last >= 0 ? root.barHeight - root.barHeightAt(root.last) - height - 8 : 0
        color: Qt.rgba(Theme.islandBase.r * 0.7 + Theme.text.r * 0.06, Theme.islandBase.g * 0.7 + Theme.text.g * 0.06, Theme.islandBase.b * 0.7 + Theme.text.b * 0.06, 0.98)
        border.width: 1
        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)

        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.9
        layer.enabled: scale < 0.999
        layer.smooth: true
        transformOrigin: Item.Bottom
        transform: Translate {
            y: tip.shown ? 0 : 5
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }
        visible: opacity > 0

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
        Behavior on x { enabled: tip.moving; NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
        Behavior on y { enabled: tip.moving; NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
        Behavior on width { enabled: tip.moving; NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
        Behavior on height { enabled: tip.moving; NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }

        Column {
            id: tipCol
            anchors.centerIn: parent
            spacing: 1
            Label {
                id: tipTitle
                anchors.horizontalCenter: parent.horizontalCenter
                text: tip.title
                font.pixelSize: tip.detail ? Theme.fontSmall : Theme.fontSize
                dim: tip.detail !== ""
                strong: tip.detail === ""
                tabular: true
            }
            Label {
                id: tipDetail
                anchors.horizontalCenter: parent.horizontalCenter
                visible: tip.detail !== ""
                text: tip.detail
                strong: true
                tabular: true
            }
        }
        // the text settles in when the card moves to another bar
        Connections {
            target: root
            function onLastChanged() {
                if (tip.moving)
                    textIn.restart();
            }
        }
        ParallelAnimation {
            id: textIn
            NumberAnimation { target: tipCol; property: "opacity"; from: 0.35; to: 1; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: tipCol; property: "anchors.verticalCenterOffset"; from: 2; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
    }

    Row {
        anchors.top: row.bottom
        anchors.topMargin: 4
        width: parent.width
        spacing: row.spacing
        visible: root.labels.length > 0
        Repeater {
            model: root.labels
            Label {
                required property string modelData
                required property int index
                width: (row.width - row.spacing * (root.values.length - 1)) / Math.max(1, root.values.length)
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                dim: index !== root.highlight && index !== root.active
                font.pixelSize: 10
            }
        }
    }
}
