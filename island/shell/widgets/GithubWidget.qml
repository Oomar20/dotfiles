// GitHub: reviews waiting on you and your open pull requests with CI state.
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property var gh: Daemon.github
    readonly property var mine: gh.mine || []
    readonly property bool failing: mine.some(p => p.ci === "FAILURE" || p.ci === "ERROR")
    available: gh.ok === true
    panelWidth: 400

    function ciColor(ci: string): color {
        return ci === "SUCCESS" ? "#7bd88f" : ci === "FAILURE" || ci === "ERROR" ? Theme.danger : ci === "PENDING" || ci === "EXPECTED" ? Theme.timer : Theme.faint;
    }

    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf09b; brand: true; size: 13 }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        visible: (w.gh.reviewCount || 0) > 0
        text: w.gh.reviewCount + " to review"
        color: Theme.primary
        strong: true
    }
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        visible: (w.gh.mineCount || 0) > 0
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: w.failing ? Theme.danger : w.ciColor(w.mine[0]?.ci ?? "") }
        BarLabel { anchors.verticalCenter: parent.verticalCenter; text: w.gh.mineCount + " open"; dim: true }
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        visible: !w.gh.reviewCount && !w.gh.mineCount
        text: (w.gh.today || 0) + " today"
        dim: true
    }

    panel: Component {
        Column {
            spacing: 12
            width: parent ? parent.width : 360

            PanelTitle { icon: 0xf09b; brand: true; title: w.gh.login || "GitHub"; note: (w.gh.today || 0) + " contributions today" }

            // last 14 days
            Row {
                spacing: 4
                Repeater {
                    model: w.gh.days || []
                    Rectangle {
                        required property var modelData
                        readonly property real peak: Math.max(1, ...(w.gh.days || []).map(d => d.count))
                        width: 20
                        height: 20
                        radius: 5
                        color: modelData.count === 0 ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                            : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.3 + 0.7 * modelData.count / peak)
                        HoverHandler { id: dh }
                        Label {
                            anchors.centerIn: parent
                            visible: dh.hovered
                            text: modelData.count
                            font.pixelSize: 10
                            color: Theme.islandBase
                            strong: true
                        }
                    }
                }
            }

            Label { text: "Waiting for your review"; strong: true }
            Column {
                width: parent.width
                Repeater {
                    model: w.gh.review || []
                    LinkRow {
                        required property var modelData
                        title: modelData.title
                        sub: modelData.repo + " #" + modelData.number + (modelData.author ? " · " + modelData.author : "")
                        detail: Fmt.ago(modelData.updated)
                        url: modelData.url
                        dot: Theme.primary
                    }
                }
                Label { visible: !(w.gh.review || []).length; text: "Nothing right now"; dim: true; leftPadding: 8 }
            }

            Label { text: "Your pull requests"; strong: true }
            Column {
                width: parent.width
                Repeater {
                    model: w.mine
                    LinkRow {
                        required property var modelData
                        title: (modelData.draft ? "Draft · " : "") + modelData.title
                        sub: modelData.repo + " #" + modelData.number
                            + (modelData.ci ? " · CI " + modelData.ci.toLowerCase() : "")
                            + (modelData.review === "APPROVED" ? " · approved" : modelData.review === "CHANGES_REQUESTED" ? " · changes requested" : "")
                        detail: Fmt.ago(modelData.updated)
                        url: modelData.url
                        dot: w.ciColor(modelData.ci)
                    }
                }
                Label { visible: !w.mine.length; text: "None open"; dim: true; leftPadding: 8 }
            }
        }
    }
}
