// Apps using the most CPU, grouped by program name. Reads `ps` every
// 5 seconds (every 2 while a panel shows the list).
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property var apps: []      // [{ name, cpu (percent of one core), count }]
    property bool detailed: false
    readonly property var top: apps[0] ?? null
    readonly property int cores: _cores

    property int _cores: 1
    Process {
        running: true
        command: ["nproc"]
        stdout: StdioCollector { onStreamFinished: root._cores = parseInt(text) || 1 }
    }

    Process {
        id: ps
        command: ["ps", "-eo", "pcpu=,comm=", "--sort=-pcpu"]
        stdout: StdioCollector {
            onStreamFinished: {
                const by = {};
                for (const l of text.split("\n").slice(0, 80)) {
                    const m = l.trim().match(/^([\d.]+)\s+(.+)$/);
                    if (!m)
                        continue;
                    let name = m[2].replace(/^(.*?)(-bin|\.bin|-wrapped)?$/, "$1");
                    if (name === "ps")
                        continue;
                    const e = by[name] || (by[name] = { name: name, cpu: 0, count: 0 });
                    e.cpu += parseFloat(m[1]);
                    e.count++;
                }
                root.apps = Object.values(by).filter(a => a.cpu > 0.05).sort((a, b) => b.cpu - a.cpu).slice(0, 10);
            }
        }
    }
    Timer {
        interval: root.detailed ? 2000 : 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: ps.running = true
    }
}
