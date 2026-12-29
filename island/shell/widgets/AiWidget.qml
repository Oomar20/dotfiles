// Claude Code: the mascot and this 5-hour block in the bar; plan limits,
// the block, today and the week in the panel. Data from islandd: activity
// from Claude Code's logs, limits from Claude Code itself.
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property var claude: Daemon.usage.claude || ({})
    readonly property var block: claude.block || ({})
    readonly property var limits: claude.limits || null
    readonly property var session: limits ? limits.session : null
    readonly property var weekly: limits ? limits.weekly : null
    readonly property color clay: "#d97757"
    // a Claude Code session is working right now
    readonly property bool busy: Daemon.claude.working > 0
    // the mascot dozes off when you've been away from Claude for a while
    readonly property bool quiet: !(claude.last > 0) || Clock.date.getTime() - claude.last > 10 * 60000
    // and holds still when nobody can see him
    readonly property bool watched: Focus.mode === "normal" && !Focus.away && !Focus.locked
    readonly property real secsLeft: block.active ? Math.max(0, block.end - Clock.date.getTime()) / 1000 : 0
    available: claude.ok === true
    panelWidth: 380

    HoverHandler { id: hover; parent: w }
    Clawd {
        anchors.verticalCenter: parent.verticalCenter
        color: w.clay
        busy: w.busy
        sleepy: w.quiet
        hovered: hover.hovered
        playing: w.watched
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        text: w.session ? Math.round(w.session.used) + "%" : w.block.active ? String(w.block.messages) : "idle"
        tabular: true
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        visible: w.block.active === true
        text: Fmt.duration(w.secsLeft - w.secsLeft % 60) + (w.room >= 195 ? " left" : "")
        dim: true
        tabular: true
    }

    panel: Component {
        Column {
            spacing: 14
            width: parent ? parent.width : 340
            // fresh limits if the last ones are a few minutes old
            Component.onCompleted: Daemon.send({ cmd: "refresh", topic: "usage" })

            Item {
                width: parent.width
                height: 30
                Rectangle {
                    id: badge
                    width: 34
                    height: 30
                    radius: 9
                    color: Qt.rgba(w.clay.r, w.clay.g, w.clay.b, 0.16)
                    Clawd { anchors.centerIn: parent; color: w.clay; busy: w.busy; sleepy: w.quiet; playing: w.watched }
                }
                Label { anchors.left: badge.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "Claude Code"; strong: true; font.pixelSize: 15 }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: w.busy ? "working" : w.claude.last ? "last active " + Fmt.time(w.claude.last) : ""
                    color: w.busy ? w.clay : Theme.textDim
                    font.pixelSize: Theme.fontSmall
                }
            }

            Meter {
                visible: w.session !== null
                label: "5-hour limit"
                accent: w.clay
                fraction: (w.session?.used ?? 0) / 100
                value: Math.round(w.session?.used ?? 0) + "%"
                note: w.session?.resetsAt ? "resets " + Fmt.when(w.session.resetsAt) : ""
            }
            Meter {
                visible: w.weekly !== null
                label: "Weekly limit"
                accent: w.clay
                fraction: (w.weekly?.used ?? 0) / 100
                value: Math.round(w.weekly?.used ?? 0) + "%"
                note: w.weekly?.resetsAt ? "resets " + Fmt.when(w.weekly.resetsAt) : ""
            }
            Label {
                visible: w.limits === null
                width: parent.width
                text: "Checking your limits…"
                wrapMode: Text.WordWrap
                dim: true
                font.pixelSize: Theme.fontSmall
            }
            // normally at most 15 min old; say so when they couldn't be refreshed
            Label {
                visible: w.limits !== null && Clock.date.getTime() - w.limits.asOf > 25 * 60000
                text: "Limits last checked " + Fmt.when(w.limits?.asOf ?? 0)
                dim: true
                font.pixelSize: Theme.fontSmall
            }
            // without limits, at least show the time left in the (guessed) block
            Meter {
                visible: w.block.active === true && w.session === null
                label: "This block"
                accent: w.clay
                fraction: w.block.active ? 1 - w.secsLeft / (5 * 3600) : 0
                value: Fmt.duration(w.secsLeft - w.secsLeft % 60) + " left"
                note: "ends " + Fmt.time(w.block.end || 0)
            }
            Label { visible: w.block.active !== true; text: "No block running. The next message starts one."; dim: true }

            Row {
                spacing: 28
                Repeater {
                    model: [
                        [w.block.active ? String(w.block.messages) : "–", "messages this block"],
                        [w.block.active ? Fmt.count(w.block.output) : "–", "tokens written"],
                        [Fmt.count(w.claude.today?.output ?? 0), "written today"]
                    ]
                    Column {
                        required property var modelData
                        Label { text: modelData[0]; font.pixelSize: 20; strong: true; tabular: true }
                        Label { text: modelData[1]; dim: true; font.pixelSize: Theme.fontSmall }
                    }
                }
            }

            Label { text: "Messages this week"; strong: true }
            BarChart {
                values: (w.claude.week || []).map(d => d.messages)
                labels: (w.claude.week || []).map(d => Fmt.weekday(d.day))
                tips: (w.claude.week || []).map((d, i, a) => ({
                    title: i === a.length - 1 ? "Today" : Qt.formatDate(new Date(d.day), "dddd"),
                    detail: d.messages ? d.messages + " messages · " + Fmt.count(d.output) + " tokens" : "No activity"
                }))
                highlight: 6
                accent: w.clay
                barHeight: 50
            }
        }
    }
}
