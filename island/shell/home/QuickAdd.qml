// The "add" line of the to-dos. Shows what it understood while you type
// ("Dentist 3pm" is an event); Enter adds it and says where it went.
import QtQuick
import qs
import qs.components
import qs.services

Item {
    id: root
    property alias input: field
    property bool underline: true
    property string placeholder: "Add a to-do, or an event: Dentist 3pm"
    signal eventAdded(real start)

    readonly property var preview: field.text.trim() ? Agenda.parse(field.text) : null
    property string said: ""
    // a to-do was just finished: says so here, with a way back
    readonly property bool undoable: Agenda.finished !== null && field.text === ""

    height: 36

    Rectangle {
        visible: root.underline
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: field.activeFocus ? Theme.primary : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: field.forceActiveFocus() }

    Icon {
        width: 18       // as wide as the checkboxes below
        anchors.verticalCenter: parent.verticalCenter
        code: root.said || root.undoable ? 0xf00c : 0xf067
        size: 12
        color: field.activeFocus || root.said || root.undoable ? Theme.primary : Theme.textDim
    }
    TextInput {
        id: field
        anchors.left: parent.left
        anchors.leftMargin: 30
        anchors.right: hint.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        selectionColor: Theme.primary
        selectedTextColor: Theme.surface
        font.family: Theme.font
        font.pixelSize: 14
        clip: true
        onTextEdited: root.said = ""

        Label {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            visible: field.text === ""
            text: root.undoable ? "Finished: " + Agenda.finished.text : root.said || root.placeholder
            textFormat: Text.PlainText
            elide: Text.ElideRight
            dim: true
            opacity: root.said || root.undoable ? 1 : 0.7
            font.pixelSize: 14
        }
        function submit(): void {
            const r = root.preview, msg = Agenda.quickAdd(text);
            if (!msg)
                return;
            text = "";
            if (r.kind === "event") {
                root.said = msg.replace(/ · .*/, "") + ", " + Qt.formatDateTime(new Date(r.start), "ddd " + (Settings.clock24h ? "HH:mm" : "h:mm AP"));
                saidTimer.restart();
                root.eventAdded(r.start);
            }
        }
        Keys.onReturnPressed: submit()
        Keys.onEnterPressed: submit()
    }
    Timer { id: saidTimer; interval: 3500; onTriggered: root.said = "" }

    // what Enter will do
    Label {
        id: hint
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.undoable ? "Undo" : !root.preview ? "" : root.preview.kind === "event"
            ? "Event, " + Qt.formatDateTime(new Date(root.preview.start), "ddd " + (Settings.clock24h ? "HH:mm" : "h:mm AP"))
            : "To-do"
        color: Theme.primary
        font.pixelSize: 12
        strong: true
        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            enabled: root.undoable
            visible: enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: Agenda.undoFinish()
        }
    }
}
