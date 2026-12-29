// The pill: shows the clock, or the most important thing happening.
// Each state is a view below; Settings.pillOrder sets the priority.
// Switching fades and blurs the old view out, morphs the width, then fades
// the new one in.
import QtQuick
import QtQuick.Effects
import qs
import qs.services

Rectangle {
    id: pill

    // state name -> is it active right now
    readonly property var activeStates: ({
        osd: Osd.active,
        drop: pill.dragOver || pill.dropDone,
        code: Notifs.code !== null,
        message: Notifs.latest !== null,
        timerDone: Countdown.done,
        event: Agenda.soon !== null,
        device: Devices.current !== null,
        offer: Transfers.offer !== null,
        transfer: Transfers.transfer !== null,
        timer: Countdown.running,
        media: Media.active
    })
    // the overlay above fullscreen windows shows only these, and keeps the
    // last one while it slides away instead of going back to the clock
    property var only: null
    property bool compact: false
    // settings saved before a state existed don't list it
    readonly property var order: {
        const o = Array.from(Settings.pillOrder);
        for (const [s, before] of [["offer", "message"], ["transfer", "timer"]])
            if (o.indexOf(s) < 0)
                o.splice(o.indexOf(before) < 0 ? o.length : o.indexOf(before), 0, s);
        return o;
    }
    readonly property string wanted: {
        for (const s of order)
            if (activeStates[s] && (!only || only.indexOf(s) >= 0))
                return s;
        return only ? (shown === "clock" ? "clock" : shown) : "clock";
    }
    readonly property bool idle: only ? !only.some(s => activeStates[s]) : wanted === "clock"
    property string shown: "clock"
    readonly property bool showingClock: shown === "clock"
    readonly property bool hovered: hover.hovered

    readonly property var views: ({
        clock: clockView,
        osd: osdView,
        code: codeView,
        message: messageView,
        media: mediaView,
        timer: timerView,
        timerDone: doneView,
        drop: dropView,
        event: eventView,
        device: deviceView,
        offer: offerView,
        transfer: transferView
    })

    // a click on the clock or the song (outside its buttons) opens the home panel
    signal clicked()
    MouseArea {
        anchors.fill: parent
        cursorShape: pill.shown === "clock" || pill.shown === "media" ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (pill.shown === "clock" || pill.shown === "media") pill.clicked()
    }

    // files dragged over the pill go to the stash
    property bool dragOver: false
    property int dragCount: 0
    property bool dropDone: false
    DropArea {
        anchors.fill: parent
        anchors.margins: -8
        onEntered: drag => {
            if (!drag.hasUrls) {
                drag.accepted = false;
                return;
            }
            pill.dragCount = drag.urls.length;
            pill.dragOver = true;
            pill.dropDone = false;
        }
        onExited: pill.dragOver = false
        onDropped: drop => {
            pill.dragCount = Stash.add(drop.urls);
            pill.dragOver = false;
            pill.dropDone = pill.dragCount > 0;
            drop.accept(Qt.CopyAction);
            dropDoneTimer.restart();
        }
    }
    Timer {
        id: dropDoneTimer
        interval: 2200
        onTriggered: pill.dropDone = false
    }

    // notifications and requests to send files show large, toasts stay one line
    readonly property bool expanded: (shown === "message" || shown === "offer") && !!loader.item && loader.item.expanded === true
    implicitHeight: expanded ? Math.min(Theme.pillTallHeight, loader.item.implicitHeight + 24) : Theme.barHeight
    implicitWidth: Math.max(60, (loader.item ? loader.item.implicitWidth : 60) + Theme.pad * 2)
    radius: expanded ? 26 : height / 2
    Behavior on implicitHeight {
        NumberAnimation { duration: Theme.morphMs + 60; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    }
    Behavior on radius { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
    color: loader.item && loader.item.tint !== undefined ? Qt.tint(Theme.island, loader.item.tint) : Theme.island
    border.color: Theme.islandBorder
    border.width: 1
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
    }
    Behavior on color { ColorAnimation { duration: Theme.morphMs } }

    onWantedChanged: swap.restart()

    SequentialAnimation {
        id: swap
        ParallelAnimation {
            NumberAnimation { target: holder; property: "opacity"; to: 0; duration: Theme.fadeMs; easing.type: Easing.InQuad }
            NumberAnimation { target: holder; property: "blurAmount"; to: 1; duration: Theme.fadeMs }
        }
        ScriptAction { script: pill.shown = pill.wanted }
        ParallelAnimation {
            NumberAnimation { target: holder; property: "opacity"; to: 1; duration: Theme.fadeMs * 1.6; easing.type: Easing.OutQuad }
            NumberAnimation { target: holder; property: "blurAmount"; to: 0; duration: Theme.fadeMs * 1.6 }
        }
    }

    HoverHandler { id: hover }

    Item {
        id: holder
        property real blurAmount: 0
        anchors.fill: parent
        layer.enabled: blurAmount > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: holder.blurAmount
            blurMax: 24
        }

        Loader {
            id: loader
            anchors.centerIn: parent
            sourceComponent: pill.views[pill.shown] ?? clockView
            onLoaded: {
                item.hovered = Qt.binding(() => pill.hovered);
                if (item.compact !== undefined)
                    item.compact = Qt.binding(() => pill.compact);
            }
        }
    }

    // arrival: an accent ring that pulses twice
    Rectangle {
        id: ring
        anchors.fill: parent
        radius: pill.radius
        color: "transparent"
        border.width: 2
        border.color: loader.item && loader.item.accent !== undefined ? loader.item.accent : Theme.primary
        opacity: 0
        SequentialAnimation {
            id: pulse
            PauseAnimation { duration: 120 }
            NumberAnimation { target: ring; property: "opacity"; to: 1; duration: 180; easing.type: Easing.OutQuad }
            NumberAnimation { target: ring; property: "opacity"; to: 0.25; duration: 420; easing.type: Easing.InOutSine }
            NumberAnimation { target: ring; property: "opacity"; to: 0.9; duration: 380; easing.type: Easing.InOutSine }
            NumberAnimation { target: ring; property: "opacity"; to: 0; duration: 900; easing.type: Easing.InOutSine }
        }
    }
    Connections {
        target: Notifs
        function onPresented() { pulse.restart(); }
    }
    Connections {
        target: Transfers
        function onOffered() { pulse.restart(); }
    }

    // timer or download progress along the bottom edge
    readonly property real progress: shown === "timer" ? Countdown.progress
        : loader.item && loader.item.progress !== undefined ? loader.item.progress : -1
    Rectangle {
        visible: pill.progress >= 0
        x: pill.radius * 0.7
        y: pill.height - 3
        height: 2
        radius: 1
        width: (pill.width - pill.radius * 1.4) * Math.max(0, pill.progress)
        color: pill.shown === "timer" ? Theme.timer : loader.item && loader.item.progressColor !== undefined ? loader.item.progressColor : Theme.primary
        Behavior on width { NumberAnimation { duration: 250 } }
    }

    Component { id: clockView; ClockView {} }
    Component { id: osdView; OsdView {} }
    Component { id: codeView; CodeView {} }
    Component { id: messageView; MessageView {} }
    Component { id: mediaView; MediaView {} }
    Component { id: timerView; TimerView {} }
    Component { id: doneView; TimerDoneView {} }
    Component { id: eventView; EventView {} }
    Component { id: deviceView; DeviceView {} }
    Component { id: offerView; OfferView {} }
    Component { id: transferView; TransferView {} }
    Component { id: dropView; DropView { count: pill.dragCount; done: pill.dropDone } }
}
