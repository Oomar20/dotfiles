// The app using the most CPU right now; the top ten in the panel.
import Quickshell
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    readonly property var leader: TopCpu.top
    // share of the whole machine, like the CPU island
    function pct(a: var): string {
        return Math.round(a.cpu / TopCpu.cores) + "%";
    }
    panelWidth: 340

    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf0e7; size: 11; color: Theme.tertiary } // bolt
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), 110)
        elide: Text.ElideRight
        text: w.leader ? w.leader.name : "–"
    }
    BarLabel { anchors.verticalCenter: parent.verticalCenter; text: w.leader ? w.pct(w.leader) : ""; dim: true; tabular: true }

    panel: Component {
        Column {
            spacing: 8
            width: parent ? parent.width : 300
            Component.onCompleted: TopCpu.detailed = true
            Component.onDestruction: TopCpu.detailed = false

            PanelTitle { icon: 0xf0e7; accent: Theme.tertiary; title: "Using the CPU"; note: TopCpu.cores + " cores" }
            Repeater {
                model: TopCpu.apps
                Item {
                    required property var modelData
                    width: parent.width
                    height: 22
                    Label { width: 130; anchors.verticalCenter: parent.verticalCenter; text: modelData.name + (modelData.count > 1 ? " ×" + modelData.count : ""); elide: Text.ElideRight }
                    Rectangle {
                        x: 136
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(3, (parent.width - 136 - 48) * Math.min(1, modelData.cpu / (TopCpu.apps[0]?.cpu || 1)))
                        height: 6
                        radius: 3
                        color: Theme.tertiary
                        Behavior on width { NumberAnimation { duration: 300 } }
                    }
                    Label { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: w.pct(modelData); dim: true; tabular: true }
                }
            }
            LinkRow {
                title: "Open btop"
                onClicked: Quickshell.execDetached(["kitty", "--class", "island-btop", "btop"])
            }
        }
    }
}
