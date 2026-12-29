// Forecast: in the bar, what's coming (rain later, or the high/low);
// the next hours and the week in the panel.
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    available: Weather.ready
    panelWidth: 380

    // the first coming hour that brings rain/snow/storm
    readonly property var wet: Weather.hourly.find(h => h.code >= 51) ?? null

    Icon { anchors.verticalCenter: parent.verticalCenter; code: w.wet ? Weather.iconFor(w.wet.code, w.wet.isDay) : Weather.icon; size: 12; color: Theme.tertiary }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: w.wet ? Weather.describe(w.wet.code) + " at " + Fmt.time(w.wet.time)
            : "↑" + Math.round(Weather.high) + "°  ↓" + Math.round(Weather.low) + "°"
        tabular: true
    }

    panel: Component {
        Column {
            spacing: 14
            width: parent ? parent.width : 340

            PanelTitle { icon: Weather.icon; accent: Theme.tertiary; title: Math.round(Weather.temp) + "° · " + Weather.condition; note: Weather.place }

            Row {
                width: parent.width
                Repeater {
                    model: Weather.hourly
                    Column {
                        required property var modelData
                        width: parent.width / Math.max(1, Weather.hourly.length)
                        spacing: 6
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(new Date(modelData.time), Settings.clock24h ? "HH" : "h AP"); dim: true; font.pixelSize: Theme.fontSmall }
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; code: Weather.iconFor(modelData.code, modelData.isDay); size: 15; color: Theme.tertiary }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.temp) + "°"; tabular: true }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.islandBorder }

            Column {
                width: parent.width
                spacing: 2
                readonly property real lo: Math.min(...Weather.daily.map(d => d.low))
                readonly property real hi: Math.max(...Weather.daily.map(d => d.high))
                Repeater {
                    model: Weather.daily
                    Item {
                        id: day
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 28
                        Label { width: 52; anchors.verticalCenter: parent.verticalCenter; text: day.index === 0 ? "Today" : Qt.formatDate(new Date(modelData.date), "ddd") }
                        Icon { x: 56; anchors.verticalCenter: parent.verticalCenter; code: Weather.iconFor(modelData.code, true); size: 12; color: Theme.tertiary }
                        Label { x: 82; width: 38; anchors.verticalCenter: parent.verticalCenter; text: modelData.rain >= 20 ? modelData.rain + "%" : ""; color: "#8ab4f8"; font.pixelSize: Theme.fontSmall; tabular: true }
                        Label { x: 124; width: 32; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: Math.round(modelData.low) + "°"; dim: true; tabular: true }
                        // range bar, placed on the week's scale
                        Rectangle {
                            id: track
                            x: 166
                            width: parent.width - 166 - 40
                            anchors.verticalCenter: parent.verticalCenter
                            height: 5
                            radius: 2.5
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                            readonly property real span: Math.max(1, day.parent.hi - day.parent.lo)
                            Rectangle {
                                x: track.width * (modelData.low - day.parent.lo) / track.span
                                width: Math.max(6, track.width * (modelData.high - modelData.low) / track.span)
                                height: parent.height
                                radius: 2.5
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#8ab4f8" }
                                    GradientStop { position: 1; color: Theme.tertiary }
                                }
                            }
                        }
                        Label { anchors.right: parent.right; width: 32; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: Math.round(modelData.high) + "°"; tabular: true }
                    }
                }
            }
        }
    }
}
