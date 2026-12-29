// World clock: the first city in the bar, all of them in the panel, where
// cities can be added (type to search time zones) and removed.
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property var first: WorldClock.clocks[0] ?? null
    available: first !== null
    panelWidth: 340

    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf0ac; size: 12; color: Theme.secondary } // globe
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: w.first ? w.first.name + " " + Qt.formatTime(WorldClock.dateIn(w.first.tz, Clock.date), Settings.clock24h ? "HH:mm" : "h:mm AP") : ""
        tabular: true
    }

    panel: Component {
        Column {
            id: col
            spacing: 10
            width: parent ? parent.width : 300
            Component.onCompleted: WorldClock.loadZones()

            PanelTitle { icon: 0xf0ac; accent: Theme.secondary; title: "World clock"; note: "Here " + Qt.formatTime(Clock.date, Settings.clock24h ? "HH:mm" : "h:mm AP") }

            Repeater {
                model: WorldClock.clocks
                Item {
                    id: city
                    required property var modelData
                    readonly property var d: WorldClock.dateIn(modelData.tz, Clock.date)
                    readonly property bool night: d.getHours() < 7 || d.getHours() >= 21
                    width: col.width
                    height: 44
                    HoverHandler { id: ch }
                    Icon { anchors.verticalCenter: parent.verticalCenter; code: city.night ? 0xf186 : 0xf185; size: 12; color: city.night ? Theme.secondary : Theme.tertiary } // moon / sun
                    Column {
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        Label { text: modelData.name; strong: true }
                        Label {
                            text: WorldClock.relative(modelData.tz) + (city.d.getDate() !== Clock.date.getDate() ? " · " + Qt.formatDate(city.d, "ddd") : "")
                            dim: true
                            font.pixelSize: Theme.fontSmall
                        }
                    }
                    Label {
                        anchors.right: rm.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatTime(city.d, Settings.clock24h ? "HH:mm" : "h:mm AP")
                        font.pixelSize: 20
                        tabular: true
                    }
                    IconButton {
                        id: rm
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        code: 0xf00d
                        size: 9
                        opacity: ch.hovered ? 0.8 : 0
                        onClicked: WorldClock.remove(modelData.tz)
                    }
                }
            }

            // add a city
            Rectangle {
                width: parent.width
                height: 34
                radius: 17
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf067; size: 10; color: Theme.textDim }
                TextInput {
                    id: search
                    x: 34
                    width: parent.width - 46
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    selectionColor: Theme.primary
                    clip: true
                    Keys.onReturnPressed: if (matches.count) { WorldClock.add(matches.model[0]); text = ""; }
                    Label { visible: !search.text; text: "Add a city"; dim: true; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Column {
                width: parent.width
                Repeater {
                    id: matches
                    model: search.text.length < 2 ? [] : WorldClock.zones.filter(z => z.toLowerCase().replace(/_/g, " ").includes(search.text.toLowerCase())).slice(0, 5)
                    LinkRow {
                        required property string modelData
                        title: WorldClock.cityName(modelData)
                        detail: modelData.split("/")[0]
                        onClicked: { WorldClock.add(modelData); search.text = ""; }
                    }
                }
            }
        }
    }
}
