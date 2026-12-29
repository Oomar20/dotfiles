// The top half of the home panel: one day at a time, today unless you pick
// another. What's next, its weather, and its hours with the events on them.
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: root
    property int offset: 0      // days from today, 0-6
    implicitHeight: lanes.y + lanes.height

    readonly property real today: Agenda.dayStart(Clock.date.getTime())
    readonly property real day: _plus(today, offset)
    readonly property var events: Agenda.events.length >= 0 ? Agenda.eventsOn(day) : []
    readonly property string timeFmt: Settings.clock24h ? "HH:mm" : "h:mm AP"

    function _plus(t: real, days: int): real {
        const d = new Date(t);
        d.setDate(d.getDate() + days);
        return d.getTime();
    }

    readonly property string headline: {
        if (offset > 0) {
            const name = offset === 1 ? "tomorrow" : "on " + Qt.formatDate(new Date(day), "dddd");
            return events.length === 0 ? "Nothing planned " + name
                : events.length === 1 ? events[0].title + " " + name
                : events.length + " events " + name;
        }
        const next = Agenda.nextEvent;
        if (!next)
            return events.length ? "Nothing else today" : "Nothing planned today";
        const min = Math.ceil((next.start - Clock.date.getTime()) / 60000);
        return next.title + (min < 60 ? " in " + Math.max(1, min) + " min" : " at " + Qt.formatTime(new Date(next.start), timeFmt));
    }

    // ---------- what's next, and the weather ----------

    Label {
        anchors.left: parent.left
        anchors.right: weather.left
        anchors.rightMargin: 20
        height: 34
        text: root.headline
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: 24
        strong: true
    }
    Row {
        id: weather
        readonly property var forecast: Weather.daily[root.offset] ?? null
        visible: Weather.ready && forecast !== null
        anchors.right: parent.right
        height: 34
        spacing: 9
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: !weather.forecast ? "" : root.offset === 0 ? Weather.condition : Weather.describe(weather.forecast.code)
            dim: true
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            code: !weather.forecast ? 0xf0c2 : root.offset === 0 ? Weather.icon : Weather.iconFor(weather.forecast.code, true)
            size: 17
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: !weather.forecast ? "" : root.offset === 0 ? Math.round(Weather.temp) + "°"
                : Math.round(weather.forecast.high) + "° / " + Math.round(weather.forecast.low) + "°"
            font.pixelSize: 20
            strong: true
            tabular: true
        }
    }

    // ---------- today and the six days after it ----------

    Row {
        id: days
        x: -10      // the first day's text lines up with the headline
        y: 44
        spacing: 4
        Repeater {
            model: 7
            Rectangle {
                id: cell
                required property int index
                readonly property real date: root._plus(root.today, index)
                readonly property bool chosen: index === root.offset
                readonly property bool busy: Agenda.events.length > 0 && Agenda.eventsOn(date).length > 0
                width: name.implicitWidth + 20
                height: 28
                radius: 14
                color: chosen ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, cellArea.containsMouse ? 0.1 : 0)
                Label {
                    id: name
                    anchors.centerIn: parent
                    text: cell.index === 0 ? "Today" : Qt.formatDate(new Date(cell.date), "ddd d")
                    strong: cell.chosen
                    tabular: true
                    color: cell.chosen ? Theme.surface : cell.busy ? Theme.text : Theme.textDim
                }
                // something is planned
                Rectangle {
                    visible: cell.busy && !cell.chosen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: 4; height: 4; radius: 2
                    color: Theme.primary
                }
                MouseArea { id: cellArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.offset = cell.index }
            }
        }
    }

    // ---------- the hours ----------

    readonly property int columns: 16
    readonly property real colW: width / columns
    // today starts now; other days at 8:00, or earlier if something does
    readonly property real from: {
        const d = new Date(offset === 0 ? Clock.date.getTime() : day);
        let h = d.getHours();
        if (offset > 0)
            h = events.reduce((min, e) => e.allDay ? min : Math.min(min, new Date(e.start).getHours()), 8);
        d.setHours(h, 0, 0, 0);
        return d.getTime();
    }
    readonly property real to: from + columns * 3600000
    readonly property var forecast: Weather.hours.filter(h => h.time >= from && h.time < to)

    Row {
        id: hours
        y: 88
        Repeater {
            model: root.columns
            Item {
                id: hour
                required property int index
                readonly property real time: root.from + index * 3600000
                readonly property var sky: root.forecast.find(h => h.time === time) ?? null
                readonly property var before: root.forecast.find(h => h.time === time - 3600000) ?? null
                readonly property int glyph: sky ? Weather.iconFor(sky.code, sky.isDay) : 0
                // the sky is drawn where it changes
                readonly property bool changed: sky !== null && (!before || Weather.iconFor(before.code, before.isDay) !== glyph)
                width: root.colW
                height: 56
                Label {
                    text: root.offset === 0 && hour.index === 0 ? "Now" : Qt.formatTime(new Date(hour.time), Settings.clock24h ? "HH" : "h AP")
                    dim: hour.index > 0 || root.offset > 0
                    tabular: true
                    font.pixelSize: Theme.fontSmall
                }
                Icon {
                    y: 18
                    visible: hour.changed
                    code: hour.glyph
                    size: 13
                }
                // and goes on until the next change
                Rectangle {
                    visible: hour.sky !== null
                    x: hour.changed ? 22 : -6
                    y: 24
                    width: root.colW - 6 - x
                    height: 2
                    radius: 1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                }
                Label {
                    y: 36
                    visible: hour.sky !== null
                    text: hour.sky ? Math.round(root.offset === 0 && hour.index === 0 ? Weather.temp : hour.sky.temp) + "°" : ""
                    tabular: true
                }
            }
        }
    }

    // ---------- events, under the hours they take ----------

    Item {
        id: lanes
        readonly property int laneH: 30
        // each event goes in the first lane with room for its bar and title
        readonly property var placed: {
            const ends = [], out = [];
            const shown = Agenda.events.filter(e => (e.allDay ? e.start < root.day + 86400000 && e.end > root.day
                : e.start < root.to && (e.end || e.start + 3600000) > root.from));
            shown.sort((a, b) => (!!b.allDay - !!a.allDay) || (a.start - b.start));
            for (const e of shown) {
                const a = e.allDay ? 0 : Math.max(0, (e.start - root.from) / 3600000 * root.colW);
                const b = e.allDay ? root.width : Math.min(root.width, ((e.end || e.start + 3600000) - root.from) / 3600000 * root.colW);
                // short ones have their title beside the bar: after it, or
                // before it at the right edge
                const beside = b - a < 160, before = beside && b + 140 > root.width;
                const x = before ? Math.max(0, a - 140) : a, end = beside && !before ? b + 140 : b;
                let lane = ends.findIndex(v => v + 8 <= x);
                if (lane < 0)
                    lane = ends.length;
                ends[lane] = end;
                out.push({ event: e, lane: lane, x: x, barX: a - x, barW: Math.max(6, b - a), w: end - x, before: before });
            }
            return out;
        }
        readonly property int count: placed.reduce((n, p) => Math.max(n, p.lane + 1), 0)
        y: hours.y + hours.height + (count ? 10 : 0)
        width: parent.width
        height: Math.min(4, count) * laneH
        clip: true

        Repeater {
            model: lanes.placed
            Item {
                id: ev
                required property var modelData
                readonly property var event: modelData.event
                readonly property bool google: event.source === "google"
                readonly property color tone: event.color || Theme.primary
                x: modelData.x
                y: modelData.lane * lanes.laneH
                width: modelData.w
                height: lanes.laneH - 4

                Rectangle {
                    x: ev.modelData.barX
                    width: ev.modelData.barW
                    height: parent.height
                    radius: 8
                    color: Qt.rgba(ev.tone.r, ev.tone.g, ev.tone.b, evHover.hovered ? 0.6 : 0.4)
                }
                Label {
                    readonly property bool inside: implicitWidth + 18 <= ev.modelData.barW || ev.modelData.barW >= 160
                    readonly property real room: inside ? ev.modelData.barW - 18 : parent.width - ev.modelData.barW - 8
                    width: Math.min(Math.ceil(implicitWidth), room)
                    x: inside ? ev.modelData.barX + 9 : ev.modelData.before ? ev.modelData.barX - 8 - width : ev.modelData.barX + ev.modelData.barW + 8
                    height: parent.height
                    text: ev.event.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                HoverHandler { id: evHover; cursorShape: ev.google ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { enabled: ev.google; onTapped: Agenda.openEvent(ev.event) }
                // your own events can be removed; Google's open in the browser
                IconButton {
                    id: act
                    visible: evHover.hovered
                    x: ev.modelData.barX + (ev.modelData.barW - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    code: ev.google ? (ev.event.meet ? 0xf03d : 0xf35d) : 0xf00d
                    size: 9
                    onClicked: ev.google ? Agenda.openEvent(ev.event) : Agenda.removeEvent(ev.event.id)
                }
            }
        }
    }
}
