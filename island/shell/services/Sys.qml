// CPU and memory usage from /proc, sampled every 2 s.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property real cpu: 0              // 0..1
    property var cpuHistory: []       // last 24 samples, oldest first
    property real memUsedKb: 0
    property real memTotalKb: 0
    readonly property real mem: memTotalKb > 0 ? memUsedKb / memTotalKb : 0
    readonly property real memUsedGb: memUsedKb / 1048576

    property var _prev: null

    FileView {
        id: stat
        path: "/proc/stat"
        onLoaded: root._readStat(text())
    }
    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: root._readMem(text())
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: {
            stat.reload();
            meminfo.reload();
        }
    }

    function _readStat(t: string): void {
        const f = t.split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
        const idle = f[3] + (f[4] || 0);
        const total = f.slice(0, 8).reduce((a, b) => a + b, 0);
        if (_prev) {
            const dt = total - _prev.total;
            const v = dt > 0 ? 1 - (idle - _prev.idle) / dt : 0;
            cpu = Math.max(0, Math.min(1, v));
            const h = cpuHistory.slice(-23);
            h.push(cpu);
            cpuHistory = h;
        }
        _prev = { idle, total };
    }

    function _readMem(t: string): void {
        const get = key => {
            const m = t.match(new RegExp("^" + key + ":\\s+(\\d+)", "m"));
            return m ? Number(m[1]) : 0;
        };
        memTotalKb = get("MemTotal");
        memUsedKb = memTotalKb - get("MemAvailable");
    }
}
