// Tells a mouse that moved from one that is just lying there. An item that
// appears under a resting mouse gets a hover event too, and that must not
// change what is selected. Call rest() on every key press (and when opening);
// moved(at) then stays false until the mouse has really travelled.
import QtQuick

QtObject {
    property bool live: false
    property var from: null

    function rest(): void {
        live = false;
        from = null;
    }
    // at: the mouse in scene coordinates
    function moved(at: point): bool {
        if (!live) {
            if (!from)
                from = at;
            live = Math.hypot(at.x - from.x, at.y - from.y) >= 4;
        }
        return live;
    }
}
