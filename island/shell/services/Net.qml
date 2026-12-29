// Network status via NetworkManager.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick

Singleton {
    id: root

    readonly property var devices: Networking.devices.values
    // The wired link, but only while it carries the internet: a USB-tethered phone can be
    // connected and still rank below Wi-Fi
    readonly property var wired: {
        const up = devices.filter(d => d.connected);
        const main = _routes.map(r => up.find(d => d.name === r)).find(d => d);
        if (main)
            return main.type === DeviceType.Wired ? main : null;
        return up.find(d => d.type === DeviceType.Wired) ?? null;
    }
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: wifi ? (wifi.networks.values.find(n => n.connected) ?? null) : null
    readonly property bool online: wired !== null || wifiNet !== null
    readonly property string name: wired ? "Wired" : wifiNet ? wifiNet.name : "Offline"
    // 0..1
    readonly property real signal: wifiNet ? (wifiNet.signalStrength > 1 ? wifiNet.signalStrength / 100 : wifiNet.signalStrength) : 0

    // Interfaces with a default route, preferred one first (IPv4, then IPv6)
    property var _routes: []

    Process {
        id: routes
        running: true
        command: ["sh", "-c", "ip -j -4 route show default; echo; ip -j -6 route show default"]
        stdout: StdioCollector {
            onStreamFinished: {
                const read = line => {
                    try {
                        return JSON.parse(line).sort((a, b) => (a.metric ?? 0) - (b.metric ?? 0)).map(r => r.dev);
                    } catch (e) {
                        return [];
                    }
                };
                root._routes = text.split("\n").filter(l => l.trim()).reduce((all, l) => all.concat(read(l)), []);
            }
        }
    }
    Process {
        id: watch
        running: true
        command: ["ip", "monitor", "route"]
        stdout: SplitParser { onRead: settle.restart() }
        onExited: rewatch.start()
    }
    // One change prints many lines
    Timer {
        id: settle
        interval: 200
        onTriggered: routes.running = true
    }
    Timer {
        id: rewatch
        interval: 5000
        onTriggered: {
            watch.running = true;
            routes.running = true;
        }
    }
}
