// The task manager: what's running, grouped by app, busiest first. Type to
// search (name, command or pid), click an app for its processes, click a
// column to sort by it. The × asks an app to quit (click twice); if it
// doesn't, it can be forced. `islandctl tasks` opens it too.
import Quickshell
import QtQuick
import QtQuick.Controls
import qs
import qs.components
import qs.services

Column {
    id: root
    property bool shown: false
    spacing: 10
    width: parent ? parent.width : 400

    readonly property int cpuW: 58
    readonly property int memW: 74
    readonly property int endW: 30

    property var expanded: ({})      // app key -> true
    property string confirm: ""      // row whose × was clicked once
    property string selected: ""     // row picked with the arrow keys
    property var rows: ({})          // key -> { app, proc, open }
    property var keys: []
    property real peak: 1            // the largest value in the sorted column

    function _watch(on: bool): void {
        if (on === _watching)
            return;
        _watching = on;
        Procs.watchers += on ? 1 : -1;
    }
    property bool _watching: false
    onShownChanged: {
        _watch(shown);
        confirm = "";
        if (shown) {
            selected = "";
            expanded = {};
            search.text = "";
            search.forceActiveFocus();
            rebuild(true);
        }
    }
    Component.onCompleted: if (shown) { _watch(true); search.forceActiveFocus(); rebuild(true); }
    Component.onDestruction: _watch(false)

    Connections {
        target: Procs
        function onAppsChanged() { root.rebuild(false); }
        function onSortByChanged() { root.rebuild(true); }
    }

    // fresh: sort again from the top. Otherwise the order holds still while
    // the mouse is on the list, so a row never moves away under a click.
    function rebuild(fresh: bool): void {
        const hold = !fresh && (hover.hovered || confirm !== "");
        const at = {};
        if (hold)
            keys.forEach((k, i) => at[k] = i);
        const by = Procs.sortBy;
        const tenth = v => Math.round(v * 1000);
        const cmp = (a, b) => {
            if (hold) {
                const d = (at[a.key] ?? 1e9) - (at[b.key] ?? 1e9);
                if (d)
                    return d;
            }
            if (by === "name")
                return (a.title || a.name).localeCompare(b.title || b.name) || b.cpu - a.cpu;
            return by === "mem" ? b.mem - a.mem || b.cpu - a.cpu : tenth(b.cpu) - tenth(a.cpu) || b.mem - a.mem;
        };

        const q = search.text.trim().toLowerCase();
        const has = s => s.toLowerCase().includes(q);
        const out = {}, list = [];
        let most = 0;
        for (const a of Procs.apps.slice().sort(cmp)) {
            let procs = a.procs, open = expanded[a.key] === true;
            const whole = !q || has(a.title) || has(a.name) || has(a.detail) || has(a.id);
            if (!whole) {
                // not the app itself: show just the processes that match
                procs = procs.filter(p => has(p.name) || has(p.label) || has(p.cmd) || String(p.pid).startsWith(q));
                if (!procs.length)
                    continue;
                open = open || a.procs.length > 1;
            }
            most = Math.max(most, by === "mem" ? a.mem : a.cpu);
            out[a.key] = { app: a, proc: null, open: open, part: procs.length < a.procs.length };
            list.push(a.key);
            if (!open)
                continue;
            for (const p of (whole ? alike(a, procs) : procs.slice()).sort(cmp)) {
                out[p.key] = { app: a, proc: p, open: false };
                list.push(p.key);
            }
        }
        peak = most || 1;
        rows = out;
        keys = list;
        if (confirm && !out[confirm])
            confirm = "";
        if (selected && !out[selected])
            selected = "";
        if (fresh)
            view.positionViewAtBeginning();
    }

    // the processes of one service, or more than three that do the same, become one row
    function alike(a: var, procs: var): var {
        const by = {};
        for (const p of procs)
            (by[p.unit || p.label] || (by[p.unit || p.label] = [])).push(p);
        const out = [];
        for (const what in by) {
            const ps = by[what], label = ps[0].label;
            if (ps.length <= (ps[0].unit ? 1 : 3))
                out.push(...ps);
            else
                out.push({
                    key: "g:" + a.id + ":" + what, name: label, label: label, cmd: "",
                    cpu: ps.reduce((s, p) => s + p.cpu, 0), mem: ps.reduce((s, p) => s + p.mem, 0),
                    can: ps.every(p => p.can), procs: ps, roots: ps.map(p => [p.pid, p.start])
                });
        }
        return out;
    }

    // a command without folders and options
    function brief(cmd: string): string {
        return cmd.replace(/\s-.*$/, "").replace(/\/.*\//, "").replace(/^\.\//, "");
    }
    // the second line of a process
    function under(p: var): string {
        if (p.procs)
            return p.procs.length + " processes";
        let c = brief(p.cmd);
        if (/^(python|node|bash|sh)[\d.-]*$/.test(c))
            c = p.name;     // the script, not what runs it
        return "PID " + p.pid + (c && c.toLowerCase() !== p.label.toLowerCase() ? "  ·  " + c : "");
    }

    function toggle(key: string): void {
        const r = rows[key];
        if (!r || r.proc)
            return;
        expanded = Object.assign({}, expanded, { [key]: !r.open });
        rebuild(false);
    }
    function move(by: int): void {
        if (!keys.length)
            return;
        const i = keys.indexOf(selected);
        const to = i < 0 ? (by > 0 ? 0 : keys.length - 1) : Math.max(0, Math.min(keys.length - 1, i + by));
        selected = keys[to];
        view.positionViewAtIndex(to, ListView.Contain);
    }

    function pct(v: real): string {
        const p = v * 100;
        return p < 0.05 ? "0%" : (p < 10 ? p.toFixed(1) : Math.round(p)) + "%";
    }
    function size(b: real): string {
        const mb = b / 1048576;
        return mb >= 1000 ? (mb / 1024).toFixed(1) + " GB" : mb >= 1 ? Math.round(mb) + " MB" : b > 0 ? "<1 MB" : "–";
    }

    // ---- search ----
    Rectangle {
        width: parent.width
        height: 34
        radius: 17
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
        border.width: 1
        border.color: search.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.35) : "transparent"
        Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf002; size: 11; color: Theme.textDim }
        TextInput {
            id: search
            x: 34
            width: parent.width - 34 - 34
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            selectionColor: Theme.primary
            selectedTextColor: Theme.surface
            clip: true
            onTextChanged: {
                root.confirm = "";
                root.selected = "";
                root.rebuild(true);
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Down)
                    root.move(1);
                else if (event.key === Qt.Key_Up)
                    root.move(-1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.toggle(root.selected || root.keys[0] || "");
                else
                    return;
                event.accepted = true;
            }
            Label { visible: !search.text; text: "Search by name, command or PID"; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            visible: search.text !== ""
            code: 0xf00d
            size: 10
            onClicked: { search.text = ""; search.forceActiveFocus(); }
        }
    }

    // ---- columns: click to sort ----
    component Heading: Item {
        id: head
        property string by
        property string title
        property bool atRight: true
        readonly property bool active: Procs.sortBy === by
        height: 22
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: head.atRight ? head.width - width : 0
            spacing: 4
            Icon { anchors.verticalCenter: parent.verticalCenter; visible: head.active; code: head.by === "name" ? 0xf0d8 : 0xf0d7; size: 9; color: Theme.primary }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: head.title
                font.pixelSize: Theme.fontSmall
                strong: head.active
                color: head.active ? Theme.primary : headArea.containsMouse ? Theme.text : Theme.textDim
            }
        }
        MouseArea {
            id: headArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Procs.sortBy = head.by
        }
    }
    Item {
        width: parent.width
        height: 22
        Heading { x: 8; width: 80; by: "name"; title: "Name"; atRight: false }
        Heading { x: parent.width - root.endW - root.memW - root.cpuW; width: root.cpuW; by: "cpu"; title: "CPU" }
        Heading { x: parent.width - root.endW - root.memW; width: root.memW; by: "mem"; title: "Memory" }
    }

    // ---- list ----
    Item {
        width: parent.width
        height: 10 * 34

        Label {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 40)
            visible: !root.keys.length
            dim: true
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: Procs.ready ? "Nothing running matches “" + search.text.trim() + "”" : "Reading processes…"
        }

        ListView {
            id: view
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            // rows are told apart by key, so they keep their state (hover,
            // a pending ×) when the numbers change
            model: ScriptModel { values: root.keys }
            HoverHandler { id: hover; onHoveredChanged: if (!hovered) root.confirm = "" }

            delegate: Rectangle {
                id: row
                required property string modelData
                readonly property var d: root.rows[modelData] ?? null
                readonly property var app: d ? d.app : null
                readonly property var proc: d ? d.proc : null
                readonly property var item: proc ?? app
                readonly property string phase: Procs.asked, Procs.now, Procs.phase(modelData)
                readonly property bool asking: root.confirm === modelData
                readonly property bool over: rowHover.hovered
                readonly property bool many: !!app && !proc && app.procs.length > 1

                width: view.width
                height: proc ? 40 : 34
                radius: 10
                color: over || root.selected === modelData ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"
                HoverHandler { id: rowHover }

                // ties the processes to their app
                Rectangle {
                    visible: !!row.proc
                    x: 16
                    width: 1
                    height: parent.height
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                }
                // a process: its share of the app
                Rectangle {
                    readonly property real all: !row.proc ? 0 : Procs.sortBy === "mem" ? row.app.mem : Procs.sortBy === "cpu" ? row.app.cpu : 0
                    x: 28
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height - 4
                    width: all > 0 ? (parent.width - x) * (Procs.sortBy === "mem" ? row.proc.mem : row.proc.cpu) / all : 0
                    visible: width > 2
                    radius: Math.min(8, width / 2)
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.07)
                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                }

                // its share, next to the busiest app
                Rectangle {
                    readonly property real share: !row.app || row.proc || Procs.sortBy === "name" ? 0
                        : (Procs.sortBy === "mem" ? row.app.mem : row.app.cpu) / root.peak
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height - 4
                    width: parent.width * share
                    visible: width > 2
                    radius: Math.min(8, width / 2)
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.11)
                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: row.many ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (row.many) root.toggle(row.modelData)
                }

                AppIcon {
                    id: icon
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.proc
                    size: 18
                    source: row.app ? row.app.icon : ""
                    fallback: row.app && row.app.id === "kernel" ? 0xf2db : row.app && row.app.detail === "game" ? 0xf11b : 0xf013 // microchip / gamepad / gear
                }
                // a process: what it does, and which one it is
                Column {
                    visible: !!row.proc
                    x: 36
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    opacity: row.phase === "ending" ? 0.5 : 1
                    readonly property real room: row.width - x - root.endW - root.memW - root.cpuW - 8
                    Label {
                        width: Math.min(implicitWidth, parent.room)
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        font.pixelSize: Theme.fontSize - 1
                        text: row.proc ? row.proc.label : ""
                    }
                    Label {
                        width: Math.min(implicitWidth, parent.room)
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        tabular: true
                        color: Theme.textDim
                        opacity: 0.6
                        font.pixelSize: Theme.fontSmall - 1
                        text: row.proc ? root.under(row.proc) : ""
                    }
                }
                Row {
                    visible: !row.proc
                    x: 36
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    opacity: row.phase === "ending" ? 0.5 : 1
                    readonly property real room: row.width - x - root.endW - root.memW - root.cpuW - 8
                    Label {
                        id: title
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.room - (count.visible ? count.width + chevron.width + 12 : 0))
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: row.app ? row.app.title : ""
                    }
                    // which project or kind of thing it is
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property real spare: parent.room - title.width - 6 - (count.visible ? count.width + chevron.width + 12 : 0)
                        visible: text !== "" && spare > 30
                        width: Math.min(implicitWidth, spare)
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        color: Theme.faint
                        font.pixelSize: Theme.fontSmall
                        text: row.app ? row.app.detail : ""
                    }
                    Label {
                        id: count
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.many
                        text: row.many ? row.app.procs.length : ""
                        color: Theme.textDim
                        opacity: 0.7
                        font.pixelSize: Theme.fontSmall
                        tabular: true
                    }
                    Icon {
                        id: chevron
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.many
                        code: 0xf054
                        size: 8
                        color: Theme.textDim
                        rotation: row.d && row.d.open ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: 140 } }
                    }
                }

                // numbers, or what's happening to it
                Item {
                    anchors.right: parent.right
                    anchors.rightMargin: root.endW
                    width: root.cpuW + root.memW
                    height: parent.height
                    readonly property bool plain: !row.asking && row.phase === ""
                    Label {
                        visible: parent.plain
                        x: root.cpuW - width
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.item ? root.pct(row.item.cpu) : ""
                        tabular: true
                        dim: Procs.sortBy !== "cpu" || !!row.proc
                        font.pixelSize: row.proc ? Theme.fontSmall : Theme.fontSize
                    }
                    Label {
                        visible: parent.plain
                        x: parent.width - width
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.item ? root.size(row.item.mem) : ""
                        tabular: true
                        dim: Procs.sortBy !== "mem" || !!row.proc
                        font.pixelSize: row.proc ? Theme.fontSmall : Theme.fontSize
                    }
                    Label {
                        visible: !row.asking && row.phase !== ""
                        x: parent.width - width
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.phase === "ending" ? "Ending…" : "Not responding"
                        color: row.phase === "ending" ? Theme.textDim : Theme.danger
                        font.pixelSize: Theme.fontSmall
                    }
                    Rectangle {
                        visible: row.asking
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: endText.implicitWidth + 24
                        height: 22
                        radius: 11
                        color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, endArea.containsMouse ? 0.4 : 0.24)
                        Label {
                            id: endText
                            anchors.centerIn: parent
                            text: row.phase === "stuck" ? "Force quit" : row.proc ? (row.proc.procs ? "End all " + row.proc.procs.length : "End process")
                                // the search hides some of them: say it's more than what's listed
                                : row.d && row.d.part ? "End all " + row.app.procs.length : "End app"
                            font.pixelSize: Theme.fontSmall
                            strong: true
                        }
                        MouseArea {
                            id: endArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.confirm = "";
                                Procs.end(row.item);
                            }
                        }
                    }
                }
                // × asks, a second × takes it back
                IconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!row.item && row.item.can && row.phase !== "ending" && (row.over || row.asking)
                    code: 0xf00d
                    size: 10
                    onClicked: root.confirm = row.asking ? "" : row.modelData
                }
            }
        }
    }
}
