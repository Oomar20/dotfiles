// Weather · network · volume · notifications · battery.
import Quickshell
import QtQuick
import qs
import qs.components
import qs.services

Island {
    id: status
    spacing: 14
    signal bellClicked()
    signal controlsClicked()

    Stat {
        visible: Weather.ready
        icon: Weather.icon
        iconColor: Theme.tertiary
        text: Math.round(Weather.temp) + "°"
        sub: Weather.place
        onClicked: status.controlsClicked()
    }

    Stat {
        icon: Net.wired ? 0xf796 : 0xf1eb // ethernet / wifi
        iconColor: Net.online ? Theme.text : Theme.faint
        opacity: Net.wired ? 1 : 0.45 + 0.55 * Net.signal
        onClicked: status.controlsClicked()
    }

    Stat {
        icon: Audio.muted || Audio.volume === 0 ? 0xf6a9 : Audio.volume < 0.4 ? 0xf027 : 0xf028
        iconColor: Audio.muted ? Theme.faint : Theme.text
        text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : ""
        textColor: Audio.muted ? Theme.textDim : Theme.text
        onScrolled: dy => Audio.setVolume(Audio.volume + (dy > 0 ? 0.05 : -0.05))
        onClicked: m => m.button === Qt.RightButton
            ? Quickshell.execDetached(["pavucontrol"])
            : m.button === Qt.MiddleButton ? Audio.toggleMute() : status.controlsClicked()
    }

    // notifications: count, Do Not Disturb (right-click), history (click)
    Stat {
        icon: Settings.dnd ? 0xf1f6 : 0xf0f3 // bell-slash / bell
        iconColor: Settings.dnd ? Theme.textDim : Notifs.count > 0 ? Theme.primary : Theme.text
        text: Notifs.count > 0 ? String(Notifs.count) : ""
        onClicked: m => m.button === Qt.RightButton ? Notifs.toggleDnd() : status.bellClicked()
    }

    Stat {
        readonly property real pct: Controls.batPct
        readonly property bool low: Controls.hasBattery && !Controls.charging && pct <= 15

        visible: Controls.hasBattery
        icon: Controls.charging ? 0xf0e7 : pct >= 88 ? 0xf240 : pct >= 63 ? 0xf241 : pct >= 38 ? 0xf242 : pct >= 13 ? 0xf243 : 0xf244
        iconColor: low ? Theme.danger : Controls.charging ? Theme.primary : Theme.text
        text: Math.round(pct) + "%"
        textColor: low ? Theme.danger : Theme.text
        onClicked: status.controlsClicked()
    }
}
