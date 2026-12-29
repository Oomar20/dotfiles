// To-dos: the bar shows how many there are, the panel lists them. Same list
// as the home panel's (services/Agenda).
import QtQuick
import QtQuick.Controls
import qs
import qs.components
import qs.home
import qs.services

Widget {
    id: w
    panelWidth: 340

    // oldest first
    readonly property var sorted: Agenda.todos.slice().sort((a, b) => a.created - b.created)

    // A finished one is struck through for a moment before it goes. Kept here
    // and not in the panel, which is gone once another widget opens.
    property var leaving: []
    function finish(id: string): void {
        leaving = leaving.indexOf(id) >= 0 ? leaving.filter(x => x !== id) : leaving.concat([id]);
        leaveTimer.restart();
    }
    Timer {
        id: leaveTimer
        interval: 600
        onTriggered: {
            const ids = w.leaving;
            w.leaving = [];
            ids.forEach(id => Agenda.finishTodo(id));
        }
    }

    // ---------- bar ----------

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        code: w.sorted.length ? 0xf0ae : 0xf00c     // list / check
        size: 12
        color: w.sorted.length ? Theme.primary : Theme.textDim
    }
    BarLabel {
        anchors.verticalCenter: parent.verticalCenter
        visible: w.sorted.length > 0
        text: w.sorted.length
        tabular: true
    }

    // ---------- panel ----------

    panel: Component {
        Item {
            id: content
            width: parent ? parent.width : 308
            implicitHeight: col.implicitHeight + 4

            // ready to type as soon as it opens
            function _focus(): void { add.input.forceActiveFocus(); }
            Component.onCompleted: _focus()
            Connections {
                target: Panels
                function onOpened(who) {
                    if (who && who.widget === w) {
                        list.contentY = 0;
                        content._focus();
                    }
                }
            }

            Column {
                id: col
                x: 6
                y: 2
                width: parent.width - 12
                spacing: 10

                Flickable {
                    id: list
                    // up to six; more scroll, the half line shows there's more
                    readonly property int rowH: 32
                    readonly property bool scrolls: w.sorted.length > 6
                    width: parent.width + 6
                    height: scrolls ? rowH * 5.5 : contentHeight
                    visible: w.sorted.length > 0
                    contentHeight: w.sorted.length * rowH
                    clip: scrolls
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        id: bar
                        policy: list.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                        padding: 0
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: Theme.text
                            opacity: bar.pressed ? 0.6 : bar.hovered ? 0.45 : 0.22
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }
                    }
                    onContentHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))

                    // go to one that was just added (or brought back)
                    property var known: w.sorted.map(t => t.id)
                    function _follow(): void {
                        const old = known;
                        known = w.sorted.map(t => t.id);
                        const i = w.sorted.findIndex(t => old.indexOf(t.id) < 0);
                        if (i >= 0)
                            contentY = Math.max(0, Math.min(contentHeight - height, Math.max((i + 1.5) * rowH - height, Math.min(contentY, (i - 0.5) * rowH))));
                    }
                    Connections {
                        target: w
                        function onSortedChanged() { Qt.callLater(list._follow); }
                    }

                    Column {
                        width: col.width - (list.scrolls ? 10 : 0)
                        Repeater {
                            model: w.sorted
                            // a click finishes it, a second one takes that back
                            Item {
                                id: line
                                required property var modelData
                                readonly property bool leaving: w.leaving.indexOf(modelData.id) >= 0
                                width: parent.width
                                height: list.rowH
                                // fades out as it's cut off at the top or bottom
                                readonly property real inView: Math.min(1, (y + height - list.contentY) / height, (list.contentY + list.height - y) / height)
                                opacity: list.scrolls ? Math.max(0, inView) : 1
                                HoverHandler { id: hover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: w.finish(line.modelData.id)
                                }
                                Rectangle {
                                    id: box
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: line.leaving ? Theme.primary : "transparent"
                                    border.color: line.leaving || hover.hovered ? Theme.primary : Theme.outline
                                    border.width: 1.5
                                    Icon {
                                        anchors.centerIn: parent
                                        visible: line.leaving || hover.hovered
                                        code: 0xf00c
                                        size: 9
                                        color: line.leaving ? Theme.surface : Theme.primary
                                    }
                                }
                                Label {
                                    x: 30       // lines up with the add line's text
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(Math.ceil(implicitWidth), parent.width - x - 12 - 22)
                                    text: line.modelData.text
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    font.pixelSize: 14
                                    font.strikeout: line.leaving
                                    opacity: line.leaving ? 0.45 : 1
                                }
                                IconButton {
                                    anchors.right: parent.right
                                    anchors.rightMargin: -5
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: hover.hovered
                                    code: 0xf00d
                                    size: 10
                                    color: Theme.textDim
                                    onClicked: Agenda.removeTodo(line.modelData.id)
                                }
                            }
                        }
                    }
                }

                QuickAdd {
                    id: add
                    width: parent.width
                    height: 28
                    underline: false
                    placeholder: "Add a to-do"
                }
            }
        }
    }
}
