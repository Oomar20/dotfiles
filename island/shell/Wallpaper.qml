// Draws the wallpaper on the background layer and cross-fades on change.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "island-wallpaper"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.surface

    property bool aFront: true
    readonly property Image front: aFront ? imgA : imgB
    readonly property Image back: aFront ? imgB : imgA

    function show(path: string): void {
        const url = path ? "file://" + path : "";
        if (front.source.toString() === url)
            return;
        back.opacity = 0;
        back.z = 1;
        front.z = 0;
        back.source = url;
    }

    Connections {
        target: Settings
        function onWallpaperChanged() { root.show(Settings.wallpaper); }
    }
    Component.onCompleted: show(Settings.wallpaper)

    // decode at the screen's size, not the file's (a 4K picture would
    // otherwise keep ~33 MB per layer in memory)
    readonly property real dpr: screen ? screen.devicePixelRatio : 1
    component Layer: Image {
        anchors.fill: parent
        sourceSize: Qt.size(Math.ceil(root.width * root.dpr), Math.ceil(root.height * root.dpr))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: 0
    }

    Layer {
        id: imgA
        onStatusChanged: if (status === Image.Ready && root.back === imgA) fadeIn.start()
    }
    Layer {
        id: imgB
        onStatusChanged: if (status === Image.Ready && root.back === imgB) fadeIn.start()
    }

    SequentialAnimation {
        id: fadeIn
        NumberAnimation { target: root.back; property: "opacity"; to: 1; duration: Theme.colorMs; easing.type: Easing.InOutQuad }
        ScriptAction {
            script: {
                root.aFront = !root.aFront;
                root.back.source = "";   // let the old picture go
            }
        }
    }
}
