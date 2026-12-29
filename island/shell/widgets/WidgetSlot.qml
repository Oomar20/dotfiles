// A row of bar widgets, picked by name (Settings.widgetsLeft / widgetsRight).
// Names: ai (or claude), todo, github, pomodoro, forecast, worldtime, screentime, topcpu, wallpaper.
import QtQuick
import qs
import qs.services

Row {
    id: slot
    property var names: []
    // room the slot may use; widgets that don't fit are hidden, starting
    // with the ones nearest the pill (the end for the left slot, the start
    // for the right one)
    property real budget: 1e6
    property bool dropFromStart: false
    signal opened(Item widget)

    property var widths: []
    function _setWidth(i: int, w: real): void {
        const a = widths.slice();
        a[i] = w;
        widths = a;
    }
    readonly property var fits: {
        const n = rep.count, out = new Array(n).fill(false);
        let used = 0;
        for (let k = 0; k < n; k++) {
            const i = dropFromStart ? n - 1 - k : k;
            const w = widths[i] || 0;
            if (w === 0)
                continue;
            if (used + w <= budget) {
                out[i] = true;
                used += w + spacing;
            } else {
                break;
            }
        }
        return out;
    }

    spacing: Theme.gap

    readonly property var known: ({
        ai: aiW, claude: aiW, todo: todoW, github: githubW, pomodoro: pomodoroW, forecast: forecastW,
        worldtime: worldW, screentime: screenW, topcpu: cpuW, wallpaper: wallW
    })

    // open a widget's panel by name (IPC: widgets open <name>)
    function open(name: string): bool {
        for (let i = 0; i < rep.count; i++) {
            const l = rep.itemAt(i);
            if (l && slot.known[l.modelData] === slot.known[name] && l.item && l.visible && l.item.available) {
                slot.opened(l.item);
                return true;
            }
        }
        return false;
    }

    Repeater {
        id: rep
        model: slot.names.filter(n => slot.known[n] !== undefined)
        Loader {
            id: ld
            required property string modelData
            required property int index
            readonly property real want: item && item.available ? item.implicitWidth : 0
            visible: slot.fits[index] === true
            sourceComponent: slot.known[modelData]
            onLoaded: {
                item.room = Qt.binding(() => slot.budget);
                item.opened.connect(w => slot.opened(w));
            }
            onWantChanged: slot._setWidth(index, want)
            Component.onCompleted: slot._setWidth(index, want)
        }
    }

    Component { id: aiW; AiWidget {} }
    Component { id: todoW; TodoWidget {} }
    Component { id: githubW; GithubWidget {} }
    Component { id: pomodoroW; PomodoroWidget {} }
    Component { id: forecastW; ForecastWidget {} }
    Component { id: worldW; WorldTimeWidget {} }
    Component { id: screenW; ScreenTimeWidget {} }
    Component { id: cpuW; TopCpuWidget {} }
    Component { id: wallW; WallpaperWidget {} }
}
