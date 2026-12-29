// Requests to open panels that live on each screen's bar; the bar on the
// focused monitor answers.
pragma Singleton
import Quickshell
import Quickshell.Hyprland
import QtQuick

Singleton {
    id: root
    signal homeRequested()
    signal controlsRequested(string section)   // "", wifi, bt, output
    signal widgetRequested(string name)
    signal lockRequested()
    // a panel opened: the others close, so only one is up at a time
    signal opened(var who)

    // switching workspace closes whatever is up
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() { root.opened(null); }
        // special workspaces (Super+S) don't count as a focus change
        function onRawEvent(event) { if (event.name === "activespecial") root.opened(null); }
    }
}
