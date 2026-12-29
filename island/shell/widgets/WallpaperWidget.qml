// Wallpaper picker: your pictures, or Wallhaven. The theme follows the
// new wallpaper (matugen) like any other change.
// My pictures: click to set; the trash button (on hover) moves a picture to
// the trash. Wallhaven: Enter searches, the chips sort, scrolling down loads
// the next page; the clone button finds similar pictures.
import Quickshell.Widgets
import QtQuick
import qs
import qs.components
import qs.services

Widget {
    id: w
    panelWidth: 560

    Icon { anchors.verticalCenter: parent.verticalCenter; code: 0xf03e; size: 12 } // image

    // A pill-shaped toggle: tabs and sort order.
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on: false
        property int h: 30
        signal clicked()
        width: cl.implicitWidth + h - 2
        height: h
        radius: h / 2
        color: on ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, cma.containsMouse ? 0.1 : 0.05)
        Label {
            id: cl
            anchors.centerIn: parent
            text: chip.text
            color: chip.on ? Theme.primary : Theme.text
            font.pixelSize: chip.h < 30 ? Theme.fontSmall : Theme.fontSize
        }
        MouseArea {
            id: cma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    // A round button on a picture, readable on any image.
    component TileButton: Rectangle {
        id: tb
        property int code
        property color tint: "#ffffff"
        signal clicked()
        width: 26
        height: 26
        radius: 13
        color: Qt.rgba(0, 0, 0, tba.containsMouse ? 0.75 : 0.5)
        Icon { anchors.centerIn: parent; code: tb.code; size: 10; color: tb.tint }
        MouseArea {
            id: tba
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
    }

    // One picture in a grid. Extra children go on top of it.
    component Tile: ClippingRectangle {
        id: tile
        property string source
        property bool current: false
        property string busy: ""       // shown over a dimmed picture
        readonly property bool hovered: hh.hovered
        default property alias extra: over.data
        signal clicked()
        radius: 12
        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
        border.width: current ? 2 : 0
        border.color: Theme.primary
        Image {
            anchors.fill: parent
            anchors.margins: tile.current ? 2 : 0
            source: tile.source
            sourceSize.width: 320
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            opacity: status === Image.Ready ? (tile.hovered || tile.current ? 1 : 0.88) : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        HoverHandler { id: hh }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
        Rectangle {
            visible: tile.busy !== ""
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
            Label { anchors.centerIn: parent; text: tile.busy; color: "#ffffff" }
        }
        Item { id: over; anchors.fill: parent }
    }

    panel: Component {
        Column {
            id: col
            spacing: 12
            width: parent ? parent.width : 520
            property string tab: "local"
            readonly property real gridMax: 360
            Component.onCompleted: {
                Wallpapers.error = "";
                Wallpapers.scan();
            }

            function search(sort: string): void {
                Wallpapers.search(q.text, sort);
                remoteGrid.positionViewAtBeginning();
            }

            PanelTitle { icon: 0xf03e; title: "Wallpaper"; note: Settings.wallpaper.split("/").pop() }

            Row {
                spacing: 6
                Chip {
                    text: "My pictures" + (Wallpapers.pictures.count ? "  " + Wallpapers.pictures.count : "")
                    on: col.tab === "local"
                    onClicked: col.tab = "local"
                }
                Chip {
                    text: "Wallhaven"
                    on: col.tab === "wallhaven"
                    onClicked: {
                        col.tab = "wallhaven";
                        q.forceActiveFocus();
                        if (!Wallpapers.results.count && !Wallpapers.searching)
                            col.search("");
                    }
                }
            }

            // search
            Rectangle {
                visible: col.tab === "wallhaven"
                width: parent.width
                height: 34
                radius: 17
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf002; size: 10; color: Theme.textDim }
                TextInput {
                    id: q
                    x: 34
                    width: parent.width - 34 - (clear.visible ? 34 : 12) - (busyLabel.visible ? busyLabel.width + 8 : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    clip: true
                    Component.onCompleted: text = Wallpapers.query
                    function go(): void {
                        // a query sorts by relevance; no query, by the top list
                        const s = Wallpapers.sorting;
                        col.search(text.trim() ? (s === "toplist" ? "relevance" : s) : (s === "relevance" ? "toplist" : s));
                    }
                    Keys.onReturnPressed: go()
                    Keys.onEnterPressed: go()
                    Label { visible: !q.text; text: "Search Wallhaven, Enter to search"; dim: true; anchors.verticalCenter: parent.verticalCenter }
                }
                Label {
                    id: busyLabel
                    visible: Wallpapers.searching
                    anchors.right: clear.visible ? clear.left : parent.right
                    anchors.rightMargin: clear.visible ? 4 : 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Searching…"
                    dim: true
                    font.pixelSize: Theme.fontSmall
                }
                IconButton {
                    id: clear
                    visible: q.text !== ""
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    code: 0xf00d // xmark
                    size: 10
                    color: Theme.textDim
                    onClicked: {
                        q.text = "";
                        q.forceActiveFocus();
                        if (Wallpapers.query)
                            col.search(Wallpapers.sorting === "relevance" ? "toplist" : Wallpapers.sorting);
                    }
                }
            }

            Row {
                visible: col.tab === "wallhaven"
                spacing: 6
                Repeater {
                    model: [["relevance", "Relevant"], ["toplist", "Top this month"], ["hot", "Hot"], ["date_added", "New"], ["random", "Random"]]
                    Chip {
                        required property var modelData
                        visible: modelData[0] !== "relevance" || Wallpapers.query !== ""
                        h: 26
                        text: modelData[1]
                        on: Wallpapers.sorting === modelData[0] || (modelData[0] === "toplist" && Wallpapers.sorting === "relevance" && !Wallpapers.query)
                        // Random again: a new shuffle
                        onClicked: if (!on || modelData[0] === "random") col.search(modelData[0])
                    }
                }
            }

            Row {
                visible: Wallpapers.error !== ""
                spacing: 10
                Label { text: Wallpapers.error; color: Theme.danger }
                Label {
                    visible: col.tab === "wallhaven" && Wallpapers.loadFailed
                    text: "Retry"
                    color: Theme.primary
                    font.underline: rma.containsMouse
                    MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Wallpapers.retry() }
                }
            }

            // --- my pictures
            GridView {
                id: localGrid
                visible: col.tab === "local"
                width: parent.width + 8
                height: Math.min(contentHeight, col.gridMax)
                cellWidth: width / 3
                cellHeight: Math.round((cellWidth - 8) * 9 / 16) + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Wallpapers.pictures
                delegate: Tile {
                    id: lt
                    required property string path
                    property bool confirming: false
                    width: localGrid.cellWidth - 8
                    height: localGrid.cellHeight - 8
                    source: "file://" + path
                    current: path === Settings.wallpaper
                    onClicked: if (!confirming) Wallpapers.set(path)
                    onHoveredChanged: if (!hovered) confirming = false

                    TileButton {
                        visible: lt.hovered && !lt.current && !lt.confirming
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        code: 0xf2ed // trash-can
                        onClicked: lt.confirming = true
                    }
                    // ask first
                    Rectangle {
                        visible: lt.confirming
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.7)
                        MouseArea { anchors.fill: parent } // swallow clicks: not "set"
                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Move to trash?"; color: "#ffffff"; font.pixelSize: Theme.fontSmall }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 6
                                TileButton { code: 0xf2ed; tint: Theme.danger; onClicked: Wallpapers.remove(lt.path) }
                                TileButton { code: 0xf00d; onClicked: lt.confirming = false }
                            }
                        }
                    }
                }
            }
            Label {
                visible: col.tab === "local" && Wallpapers.pictures.count === 0
                text: "No pictures in " + Wallpapers.folder
                dim: true
            }

            // --- Wallhaven
            GridView {
                id: remoteGrid
                visible: col.tab === "wallhaven"
                width: parent.width + 8
                height: Math.min(contentHeight, col.gridMax)
                cellWidth: width / 3
                cellHeight: Math.round((cellWidth - 8) * 9 / 16) + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Wallpapers.results
                // the next page starts loading two rows before the end
                onContentYChanged: if (contentHeight > height && contentY + height > contentHeight - cellHeight * 2) Wallpapers.more()
                delegate: Tile {
                    id: rt
                    required property string wid
                    required property string thumb
                    required property string full
                    required property string res
                    required property int favs
                    readonly property string saved: Wallpapers.savedPath(wid)
                    width: remoteGrid.cellWidth - 8
                    height: remoteGrid.cellHeight - 8
                    source: thumb
                    current: saved !== "" && saved === Settings.wallpaper
                    busy: Wallpapers.downloading === wid ? "Downloading…" : Wallpapers.queue.some(i => i.id === wid) ? "Queued" : ""
                    onClicked: Wallpapers.fetch(wid, full)

                    // saved in your pictures
                    Rectangle {
                        visible: rt.saved !== "" && !rt.current
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 6
                        width: 20
                        height: 20
                        radius: 10
                        color: Qt.rgba(0, 0, 0, 0.5)
                        Icon { anchors.centerIn: parent; code: 0xf00c; size: 9; color: "#ffffff" } // check
                    }
                    TileButton {
                        visible: rt.hovered && rt.busy === ""
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        code: 0xf24d // clone: more like this
                        onClicked: {
                            q.text = "like:" + rt.wid;
                            col.search("relevance");
                        }
                    }
                    Label {
                        visible: rt.hovered && rt.busy === ""
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 6
                        text: rt.res + "  ♥ " + rt.favs
                        font.pixelSize: 10
                        color: "#ffffff"
                        style: Text.Outline
                        styleColor: "#000000"
                    }
                }
                footer: Item {
                    width: remoteGrid.width - 8
                    height: Wallpapers.results.count || Wallpapers.page ? 30 : 0
                    Label {
                        anchors.centerIn: parent
                        dim: true
                        font.pixelSize: Theme.fontSmall
                        text: Wallpapers.searching ? (Wallpapers.results.count ? "Loading more…" : "")
                            : Wallpapers.results.count === 0 ? (Wallpapers.page ? "Nothing found" : "")
                            : Wallpapers.results.count + " of " + Wallpapers.total.toLocaleString(Qt.locale(), "f", 0)
                                + (Wallpapers.hasMore ? ", scroll for more" : "")
                    }
                }
            }
        }
    }
}
