// Design tokens. Colours come from the wallpaper (services/palette.py, which
// asks matugen) and animate on change: primary is its main colour, tertiary
// and secondary are other colours in it, picked to look different.
pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // geometry
    readonly property int barHeight: 34
    // the pill while a new notification shows large
    readonly property int pillTallHeight: 82
    readonly property int pillTallWidth: 440
    readonly property int barTop: 8
    readonly property int edge: 14
    readonly property int gap: 8
    readonly property int pad: 14

    // type
    readonly property string font: Qt.fontFamilies().indexOf("Inter") >= 0 ? "Inter" : "Noto Sans"
    readonly property string iconFont: "Font Awesome 6 Free"
    readonly property int fontSize: 13
    readonly property int fontSmall: 11
    // the bar and the pill (see BarLabel)
    readonly property string barFont: Qt.fontFamilies().indexOf("Adwaita Sans") >= 0 ? "Adwaita Sans" : font
    readonly property string numberFont: "Liberation Sans"
    readonly property int numberWeight: Font.Bold
    readonly property int barFontSize: 14
    readonly property int barFontSmall: 12

    // motion
    readonly property int morphMs: 420
    readonly property int fadeMs: 150
    // panels: open eases out over 240 ms, close is quicker and eases in
    readonly property int panelInMs: 240
    readonly property int panelOutMs: 150
    // bar panels unfold down from the bar (see HomePanel)
    readonly property int unfoldInMs: 380
    readonly property int unfoldOutMs: 230
    readonly property int unfoldFrom: 44     // height they start from
    readonly property int colorMs: 900

    // how much of the wallpaper's colour goes into the island background (0-1)
    readonly property real islandTint: 0.35

    // palette (dark defaults until the wallpaper is read)
    property color surface: "#1a1110"
    property color islandBase: "#140c0b"
    property color text: "#f1dfdb"
    property color textDim: "#d8c2be"
    property color primary: "#ffb4a7"
    property color secondary: "#e7bdb6"
    property color tertiary: "#dec48c"
    property color outline: "#a08c89"
    // nearly black, without the main colour's tint: mixing another colour into
    // the tinted islandBase would turn it grey
    property color darkest: "#140c0b"
    // dark versions of the accents, for backgrounds
    property color primaryDeep: "#73342a"
    property color tertiaryDeep: "#564519"
    readonly property color timer: "#ffb44d"
    readonly property color danger: "#ff6b6b"

    readonly property color island: Qt.rgba(islandBase.r, islandBase.g, islandBase.b, 0.74)
    readonly property color islandBorder: Qt.rgba(text.r, text.g, text.b, 0.08)
    readonly property color faint: Qt.rgba(text.r, text.g, text.b, 0.28)

    // panel backgrounds run from the main colour down to the second one
    readonly property color panelTop: _alpha(_mix(islandBase, primaryDeep, 0.4), 0.94)
    readonly property color panelMid: _alpha(islandBase, 0.95)
    readonly property color panelBottom: _alpha(_mix(darkest, tertiaryDeep, 0.5), 0.95)

    Behavior on surface { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on islandBase { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on text { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on textDim { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on primary { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on secondary { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on tertiary { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on outline { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }

    Behavior on darkest { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on primaryDeep { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }
    Behavior on tertiaryDeep { ColorAnimation { duration: root.colorMs; easing.type: Easing.InOutQuad } }

    function _alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function _mix(a: color, b: color, t: real): color {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }

    function _apply(json: string): void {
        let c;
        try {
            c = JSON.parse(json);
        } catch (e) {
            console.warn("theme: could not read the palette:", e);
            return;
        }
        const pick = name => c[name];
        surface = pick("surface") ?? surface;
        // Material's darkest surface is almost black whatever the wallpaper,
        // so mix in some of its colour (text keeps 9:1 contrast against this colour)
        const base = pick("surface_container_lowest"), tint = pick("primary_container");
        if (base && tint)
            islandBase = _mix(Qt.color(base), Qt.color(tint), islandTint);
        text = pick("on_surface") ?? text;
        textDim = pick("on_surface_variant") ?? textDim;
        primary = pick("primary") ?? primary;
        secondary = pick("secondary") ?? secondary;
        tertiary = pick("tertiary") ?? tertiary;
        outline = pick("outline") ?? outline;
        darkest = pick("surface_container_lowest") ?? darkest;
        primaryDeep = pick("primary_container") ?? primaryDeep;
        tertiaryDeep = pick("tertiary_container") ?? tertiaryDeep;
    }

    Process {
        id: palette
        command: ["python3", "-I", Quickshell.shellPath("services/palette.py"), Settings.wallpaper]
        stdout: StdioCollector {
            onStreamFinished: root._apply(text)
        }
    }

    // Re-run when the wallpaper changes (debounced).
    Timer {
        id: rerun
        interval: 60
        onTriggered: {
            palette.running = false;
            palette.running = true;
        }
    }
    Connections {
        target: Settings
        function onWallpaperChanged() { rerun.restart(); }
    }
    Component.onCompleted: rerun.restart()
}
