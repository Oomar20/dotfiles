// What each screen shows while locked: the blurred wallpaper, the time,
// what's playing, and the password field.
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import qs
import qs.components
import qs.services

Item {
    id: root
    required property var lock
    property bool hasFace: false

    Process {
        running: true
        command: ["test", "-f", Quickshell.env("HOME") + "/.face"]
        onExited: code => root.hasFace = code === 0
    }

    // ---- background ----
    Image {
        id: wall
        anchors.fill: parent
        source: Settings.wallpaper ? "file://" + Settings.wallpaper : ""
        sourceSize.width: 1280      // it's blurred; a small copy is enough
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        saturation: 0.1
        brightness: -0.08
        opacity: wall.status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.25) }
            GradientStop { position: 1; color: Qt.rgba(Theme.islandBase.r, Theme.islandBase.g, Theme.islandBase.b, 0.7) }
        }
    }

    // everything fades and rises in
    Item {
        id: content
        anchors.fill: parent
        opacity: 0
        Component.onCompleted: appear.start()
        ParallelAnimation {
            id: appear
            NumberAnimation { target: content; property: "opacity"; to: 1; duration: 420; easing.type: Easing.OutCubic }
            NumberAnimation { target: content; property: "y"; from: 24; to: 0; duration: 520; easing.type: Easing.OutCubic }
        }

        // ---- top right: weather, battery ----
        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 28
            spacing: 18
            Row {
                spacing: 7
                visible: Weather.ready
                Icon { anchors.verticalCenter: parent.verticalCenter; code: Weather.icon; color: Theme.tertiary }
                Label { anchors.verticalCenter: parent.verticalCenter; text: Math.round(Weather.temp) + "°" }
            }
            Row {
                spacing: 7
                visible: Controls.hasBattery
                Icon { anchors.verticalCenter: parent.verticalCenter; code: Controls.charging ? 0xf0e7 : 0xf240; color: Controls.batPct <= 15 ? Theme.danger : Theme.text }
                Label { anchors.verticalCenter: parent.verticalCenter; text: Math.round(Controls.batPct) + "%"; tabular: true }
            }
        }

        // ---- the time ----
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.16
            spacing: 4
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(Clock.date, Settings.clock24h ? "HH:mm" : "h:mm")
                font.pixelSize: 120
                font.weight: Font.Light
                tabular: true
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(Clock.date, "dddd, MMMM d")
                font.pixelSize: 20
                color: Theme.textDim
            }
            Item { width: 1; height: 18 }
            // next event today
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property var ev: Agenda.nextEvent
                visible: ev !== null && Agenda.dayStart(ev.start) === Agenda.dayStart(Date.now())
                width: evRow.implicitWidth + 28
                height: 34
                radius: 17
                color: Theme.island
                Row {
                    id: evRow
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf133; size: 11; color: Theme.tertiary }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.ev ? parent.parent.ev.title : ""; textFormat: Text.PlainText }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.ev ? Qt.formatTime(new Date(parent.parent.ev.start), Settings.clock24h ? "HH:mm" : "h:mm AP") : ""; dim: true }
                }
            }
        }

        // ---- who, and the password ----
        Column {
            id: login
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.6
            spacing: 16

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 76
                height: 76
                radius: 38
                color: Theme.primary
                clip: true
                Image {
                    id: face
                    anchors.fill: parent
                    source: root.hasFace ? "file://" + Quickshell.env("HOME") + "/.face" : ""
                    sourceSize.width: 152
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: face
                    visible: face.status === Image.Ready
                    maskEnabled: true
                    maskSource: faceMask
                }
                Item {
                    id: faceMask
                    anchors.fill: parent
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: width / 2 }
                }
                Label {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: (Settings.name || Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                    font.pixelSize: 32
                    strong: true
                    color: Theme.islandBase
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Settings.name || Quickshell.env("USER")
                font.pixelSize: 17
                strong: true
            }

            Rectangle {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300
                height: 46
                radius: 23
                color: Theme.island
                border.width: 1
                border.color: root.lock.error ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.7)
                    : input.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.5) : Theme.islandBorder

                TextInput {
                    id: input
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 48
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.letterSpacing: 3
                    clip: true
                    focus: true
                    enabled: !root.lock.checking
                    Component.onCompleted: forceActiveFocus()
                    onTextChanged: if (root.lock.password !== text) root.lock.password = text
                    Keys.onReturnPressed: root.lock.submit()
                    Keys.onEnterPressed: root.lock.submit()
                    Keys.onEscapePressed: text = ""

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: root.lock.checking ? "Checking…" : "Password"
                        dim: true
                        font.letterSpacing: 0
                    }
                }
                Connections {
                    target: root.lock
                    function onPasswordChanged() {
                        if (input.text !== root.lock.password)
                            input.text = root.lock.password;
                    }
                    function onFailed() { shake.restart(); }
                }

                // enter
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    radius: 17
                    color: input.text ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Icon {
                        anchors.centerIn: parent
                        code: root.lock.checking ? 0xf110 : 0xf061 // spinner / arrow-right
                        size: 12
                        color: input.text ? Theme.islandBase : Theme.textDim
                        RotationAnimation on rotation { running: root.lock.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.lock.submit() }
                }

                SequentialAnimation {
                    id: shake
                    property real x0: 0
                    ScriptAction { script: shake.x0 = field.x }
                    NumberAnimation { target: field; property: "x"; to: shake.x0 - 12; duration: 50 }
                    NumberAnimation { target: field; property: "x"; to: shake.x0 + 10; duration: 70 }
                    NumberAnimation { target: field; property: "x"; to: shake.x0 - 6; duration: 70 }
                    NumberAnimation { target: field; property: "x"; to: shake.x0; duration: 60 }
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.lock.error
                color: Theme.danger
                opacity: text ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }

        // ---- now playing ----
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            visible: Media.active
            width: mediaRow.implicitWidth + 24
            height: 44
            radius: 22
            color: Theme.island
            Row {
                id: mediaRow
                anchors.centerIn: parent
                spacing: 10
                Equalizer { anchors.verticalCenter: parent.verticalCenter; playing: Media.playing; color: Theme.tertiary }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 360)
                    elide: Text.ElideRight
                    text: Media.title + (Media.artist ? "  ·  " + Media.artist : "")
                    textFormat: Text.PlainText
                }
                IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xf048; onClicked: Media.previous() }
                IconButton { anchors.verticalCenter: parent.verticalCenter; code: Media.playing ? 0xf04c : 0xf04b; onClicked: Media.toggle() }
                IconButton { anchors.verticalCenter: parent.verticalCenter; code: 0xf051; onClicked: Media.next() }
            }
        }
    }
}
