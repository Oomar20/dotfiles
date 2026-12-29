// To-dos, with the line that adds one (or an event) on top.
import QtQuick
import QtQuick.Controls
import qs
import qs.components
import qs.services

Item {
    id: root
    property alias input: quick.input
    signal eventAdded(real start)

    // oldest first
    readonly property var sorted: Agenda.todos.slice().sort((a, b) => a.created - b.created)
    property var known: null    // ids, to tell which one is new
    // a new model sends the list back to the top: stay where it was, or go
    // to the to-do that was just added (or brought back)
    onSortedChanged: {
        const y = list.contentY, added = known ? sorted.findIndex(t => known.indexOf(t.id) < 0) : -1;
        known = sorted.map(t => t.id);
        list.model = sorted;
        list.forceLayout();
        if (added >= 0)
            list.positionViewAtIndex(added, ListView.Contain);
        else
            list.contentY = Math.max(0, Math.min(y, list.contentHeight - list.height));
    }
    function toTop(): void { list.positionViewAtBeginning(); }

    Label {
        height: 22
        text: "To-dos"
        font.pixelSize: 15
        strong: true
    }
    QuickAdd {
        id: quick
        y: 30
        width: parent.width
        onEventAdded: start => root.eventAdded(start)
    }

    ListView {
        id: list
        readonly property bool scrolls: contentHeight > height
        y: 70
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Item {
            id: td
            required property var modelData
            width: list.width - (list.scrolls ? 14 : 0)     // room for the scroll bar
            height: 34
            HoverHandler { id: tdHover }

            Rectangle {
                id: box
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                radius: 9
                color: "transparent"
                border.color: boxArea.containsMouse ? Theme.primary : Theme.outline
                border.width: 1.5
                Icon { anchors.centerIn: parent; visible: boxArea.containsMouse; code: 0xf00c; size: 9; color: Theme.primary }
            }
            Label {
                anchors.left: box.right
                anchors.leftMargin: 12
                anchors.right: remove.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: td.modelData.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 14
            }
            // a click anywhere on the line finishes it
            MouseArea { id: boxArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Agenda.finishTodo(td.modelData.id) }
            IconButton {
                id: remove
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                code: 0xf00d
                size: 9
                opacity: tdHover.hovered ? 0.8 : 0
                onClicked: Agenda.removeTodo(td.modelData.id)
            }
        }
    }
}
