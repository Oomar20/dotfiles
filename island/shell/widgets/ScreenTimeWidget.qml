// Screen time from islandd: today's total in the bar; top apps, the day by
// hour and the week in the panel.
import Quickshell
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property var st: Daemon.screentime
    readonly property var today: st.today || ({ total: 0, apps: [], hours: [] })
    available: st.ok === true
    panelWidth: 380

    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf254; size: 11; color: Theme.secondary } // hourglass
    BarLabel { anchors.verticalCenter: parent.verticalCenter; text: Fmt.duration(w.today.total); tabular: true }

    panel: Component {
        Column {
            spacing: 14
            width: parent ? parent.width : 340

            PanelTitle {
                icon: 0xf254
                accent: Theme.secondary
                title: Fmt.duration(w.today.total) + " today"
                note: w.st.average ? "7-day average " + Fmt.duration(w.st.average) : ""
            }

            Column {
                width: parent.width
                spacing: 8
                readonly property real peak: Math.max(1, ...w.today.apps.map(a => a.secs))
                Repeater {
                    model: w.today.apps.slice(0, 6)
                    Item {
                        required property var modelData
                        readonly property var entry: Focus.entryFor(modelData.cls)
                        width: parent.width
                        height: 22
                        AppIcon { anchors.verticalCenter: parent.verticalCenter; source: parent.entry?.icon ?? ""; size: 18; fallback: 0xf2d2 }
                        Label { x: 26; width: 110; anchors.verticalCenter: parent.verticalCenter; text: parent.entry?.name ?? modelData.cls; elide: Text.ElideRight }
                        Rectangle {
                            x: 142
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(4, (parent.width - 142 - 64) * modelData.secs / parent.parent.peak)
                            height: 6
                            radius: 3
                            color: Theme.secondary
                        }
                        Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: Fmt.duration(modelData.secs); dim: true; tabular: true }
                    }
                }
                Label { visible: !w.today.apps.length; text: "Nothing yet today"; dim: true }
            }

            Label { text: "By hour"; strong: true }
            BarChart {
                values: w.today.hours || []
                labels: (w.today.hours || []).map((_, i) => i % 6 === 0 ? String(i) : "")
                tips: (w.today.hours || []).map((s, h) => s ? ({
                    title: Qt.formatTime(new Date(2000, 0, 1, h), Settings.clock24h ? "HH:00" : "h AP") + " – " + Qt.formatTime(new Date(2000, 0, 1, (h + 1) % 24), Settings.clock24h ? "HH:00" : "h AP"),
                    detail: Fmt.duration(s)
                }) : "")
                highlight: Clock.date.getHours()
                accent: Theme.secondary
                barHeight: 40
            }

            Label { text: "This week"; strong: true }
            BarChart {
                values: (w.st.week || []).map(d => d.total)
                labels: (w.st.week || []).map(d => Fmt.weekday(d.day))
                tips: (w.st.week || []).map((d, i, a) => ({
                    title: i === a.length - 1 ? "Today" : Qt.formatDate(new Date(d.day), "dddd"),
                    detail: d.total ? Fmt.duration(d.total) : "No screen time"
                }))
                highlight: 6
                accent: Theme.secondary
                barHeight: 46
            }
            Label {
                visible: w.st.tracking === false || w.st.idle === true
                text: w.st.idle ? "Paused while you're away" : "Not tracking"
                dim: true
                font.pixelSize: Theme.fontSmall
            }
        }
    }
}
