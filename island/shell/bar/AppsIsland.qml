// Running apps only: pinned ones (Settings.pinned) first, in that order, then the
// rest. Hidden while nothing is open.
import Quickshell
import Quickshell.Wayland
import QtQuick
import qs
import qs.components
import qs.services

Island {
    id: root
    padding: 8
    spacing: 2
    visible: items.length > 0

    readonly property var toplevels: ToplevelManager.toplevels.values

    function idFor(appId: string): string {
        const e = Focus.entryFor(appId);
        return e ? e.id : appId;
    }

    readonly property var items: {
        DesktopEntries.applications.values; // re-run when entries load
        const open = [];
        for (const t of toplevels) {
            const id = idFor(t.appId);
            if (id && open.indexOf(id) < 0)
                open.push(id);
        }
        const pinned = (Settings.pinned || []).filter(id => open.indexOf(id) >= 0);
        return pinned.concat(open.filter(id => pinned.indexOf(id) < 0));
    }

    Repeater {
        model: root.items

        delegate: AppButton {
            required property string modelData
            appId: modelData
            windows: DesktopEntries.applications.values && root.toplevels.filter(t => root.idFor(t.appId) === modelData)
        }
    }
}
