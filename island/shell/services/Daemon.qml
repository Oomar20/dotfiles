// Connection to islandd (calendar, GitHub, AI usage, screen time, LocalSend).
// Reconnects by itself; everything here is empty until the daemon answers.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs

Singleton {
    id: root

    readonly property string path: Quickshell.env("XDG_RUNTIME_DIR") + "/island/islandd.sock"
    readonly property bool connected: sock.connected

    property var calendar: ({ status: "offline", events: [] })
    property var github: ({ ok: false })
    property var usage: ({ ok: false })
    property var claude: ({ working: 0 })    // Claude Code sessions at work right now
    property var screentime: ({ ok: false })
    property var localsend: ({ status: "off" })   // see Transfers

    readonly property bool calendarReady: calendar.status === "ok"
    readonly property var calendarEvents: calendar.events || []

    // replies to send() calls, by cmd
    signal reply(string cmd, var data)
    // files or a text arrived over LocalSend (or failed to)
    signal received(var event)

    function send(obj: var): void {
        if (!sock.connected)
            return;
        sock.write(JSON.stringify(obj) + "\n");
        sock.flush();
    }

    Socket {
        id: sock
        path: root.path
        onConnectedChanged: {
            if (connected) {
                root.send({ cmd: "hello", hypr: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") });
                root.send({ cmd: "idle", idle: idle.isIdle });
                root.send({ cmd: "subscribe" });
            } else {
                root.calendar = { status: "offline", events: root.calendar.events || [] };
                root.claude = { working: 0 };
                root.localsend = { status: "off" };
            }
        }
        onError: {}
        parser: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.topic) {
                    switch (m.topic) {
                    case "calendar": root.calendar = m.data; break;
                    case "github": root.github = m.data; break;
                    case "usage": root.usage = m.data; break;
                    case "claude": root.claude = m.data; break;
                    case "screentime": root.screentime = m.data; break;
                    case "localsend": root.localsend = m.data; break;
                    case "localsend.event": root.received(m.data); break;
                    }
                } else if (m.re) {
                    root.reply(m.re, m);
                }
            }
        }
    }

    // connect when the socket exists (no log noise while islandd is down)
    Process {
        id: probe
        command: ["test", "-S", root.path]
        onExited: code => { if (code === 0) sock.connected = true; }
    }
    Timer {
        interval: 3000
        repeat: true
        running: !sock.connected
        triggeredOnStart: true
        onTriggered: probe.running = true
    }

    // away from the keyboard: screen time pauses
    IdleMonitor {
        id: idle
        timeout: 180
        respectInhibitors: true
        onIsIdleChanged: root.send({ cmd: "idle", idle: isIdle })
    }
}
