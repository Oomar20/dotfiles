// Icon for a notification or app: an image path/URL, an icon name, or a
// fallback glyph.
import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Window
import qs
import qs.services

Item {
    id: root
    property string source: ""       // icon name, absolute path or URL
    property int size: 18
    property int fallback: 0xf0f3    // bell
    // app icons only: without their margin and drawn for this exact size
    // (see services/Icons.qml)
    property bool sharp: false

    readonly property string sharpKey: sharp && source ? Icons.keyFor(source, Math.round(size * Screen.devicePixelRatio)) : ""
    // undefined while it's being drawn
    readonly property var sharpUrl: sharpKey ? Icons.made[sharpKey] : ""
    onSharpKeyChanged: if (sharpKey) Icons.want(sharpKey)
    Component.onCompleted: if (sharpKey) Icons.want(sharpKey)

    readonly property string resolved: {
        const s = source;
        if (!s)
            return "";
        if (s.startsWith("/"))
            return "file://" + s;
        if (s.includes("://"))
            return s;
        return Quickshell.iconPath(s, true);
    }

    implicitWidth: size
    implicitHeight: size

    Image {
        anchors.fill: parent
        visible: !!root.sharpUrl
        source: root.sharpUrl || ""
    }
    IconImage {
        anchors.fill: parent
        visible: root.sharpUrl === "" && root.resolved !== ""
        source: root.sharpUrl === "" ? root.resolved : ""
    }
    Icon {
        anchors.centerIn: parent
        visible: root.sharpUrl === "" && root.resolved === ""
        code: root.fallback
        size: root.size * 0.7
        color: Theme.textDim
    }
}
