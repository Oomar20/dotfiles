// CPU (with a sparkline) and memory. Click opens the task manager, sorted by
// the one you clicked.
import QtQuick
import qs
import qs.components
import qs.services
import qs.widgets

Island {
    id: stats
    spacing: 14

    // what WidgetPanel needs to open under it
    property bool panelShown: false
    property int panelWidth: 440
    property Component panel: Component { TaskManager { shown: stats.panelShown } }
    signal opened(string sortBy)

    Stat {
        icon: 0xf2db // microchip
        text: Math.round(Sys.cpu * 100) + "%"
        onClicked: stats.opened("cpu")

        Sparkline { values: Sys.cpuHistory; color: Theme.tertiary }
    }
    Stat {
        icon: 0xf538 // memory
        text: Math.round(Sys.mem * 100) + "%"
        sub: Sys.memUsedGb.toFixed(1) + " GB"
        onClicked: stats.opened("mem")

        MiniBar {
            anchors.verticalCenter: parent.verticalCenter
            value: Sys.mem
            fill: Sys.mem > 0.9 ? Theme.danger : Theme.secondary
        }
    }
}
