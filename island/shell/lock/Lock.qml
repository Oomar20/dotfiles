// The Island lock screen, on the Wayland session-lock protocol: if the shell
// dies while locked, Hyprland keeps the screen locked. The password is
// checked with PAM (the same "login" stack hyprlock uses).
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import qs

Scope {
    id: root

    // kept across shell reloads, so editing the config never unlocks
    property alias locked: persist.locked
    property string password: ""
    property string error: ""
    readonly property bool checking: pam.active
    signal failed()

    function lock(): void {
        if (locked)
            return;
        password = "";
        error = "";
        locked = true;
    }
    function submit(): void {
        if (pam.active || password === "")
            return;
        error = "";
        pam.start();
    }

    PersistentProperties {
        id: persist
        reloadableId: "island-lock"
        property bool locked: false
    }

    PamContext {
        id: pam
        config: "login"
        onResponseRequiredChanged: {
            if (responseRequired)
                respond(root.password);
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.locked = false;
                root.password = "";
                return;
            }
            root.error = result === PamResult.MaxTries ? "Too many tries, wait a moment" : "Wrong password";
            root.password = "";
            root.failed();
        }
        onError: () => {
            root.error = "Couldn't check the password";
            root.password = "";
            root.failed();
        }
    }

    WlSessionLock {
        locked: root.locked

        WlSessionLockSurface {
            color: "black"
            LockSurface {
                anchors.fill: parent
                lock: root
            }
        }
    }
}
