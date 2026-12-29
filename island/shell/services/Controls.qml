// State and actions behind quick controls: brightness, night light, battery
// and power profile, screenshots, lock.
pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import qs

Singleton {
    id: root

    // ---------- brightness (0..1) ----------

    readonly property string backlight: "/sys/class/backlight/intel_backlight"
    property real _max: 0
    property real _cur: 0
    readonly property bool hasBrightness: _max > 0
    readonly property real brightness: _max > 0 ? _cur / _max : 0

    function setBrightness(v: real): void {
        const pct = Math.round(Math.max(0.01, Math.min(1, v)) * 100);
        _cur = pct / 100 * _max;
        Quickshell.execDetached(["brightnessctl", "-q", "set", pct + "%"]);
    }

    FileView {
        path: root.backlight + "/max_brightness"
        onLoaded: root._max = parseInt(text())
    }
    FileView {
        id: curFile
        path: root.backlight + "/brightness"
        onLoaded: root._cur = parseInt(text())
    }
    // sysfs doesn't notify, so re-read now and then (keys also change it)
    Timer {
        interval: 1500
        repeat: true
        running: true
        onTriggered: curFile.reload()
    }

    // ---------- night light (hyprsunset) ----------

    property bool night: false
    Process {
        id: sunset
        running: root.night
        command: ["hyprsunset", "-t", String(Settings.nightTemp)]
        onExited: root.night = false
    }

    // ---------- battery ----------

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat !== null && bat.ready && bat.isLaptopBattery
    readonly property real batPct: hasBattery ? (bat.percentage <= 1 ? bat.percentage * 100 : bat.percentage) : 0
    readonly property bool charging: hasBattery && (bat.state === UPowerDeviceState.Charging
        || bat.state === UPowerDeviceState.FullyCharged || bat.state === UPowerDeviceState.PendingCharge)
    readonly property bool full: hasBattery && bat.state === UPowerDeviceState.FullyCharged
    readonly property string batTime: {
        if (!hasBattery)
            return "";
        if (full)
            return "Fully charged";
        const s = charging ? bat.timeToFull : bat.timeToEmpty;
        if (!s || s <= 0)
            return charging ? "Charging" : "";
        const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60);
        return (h > 0 ? h + " h " : "") + m + " min" + (charging ? " until full" : " left");
    }

    // ---------- power profile ----------

    readonly property bool saver: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property bool performance: PowerProfiles.profile === PowerProfile.Performance
    function setProfile(p: int): void {
        PowerProfiles.profile = p;
    }
    function toggleSaver(): void {
        PowerProfiles.profile = saver ? PowerProfile.Balanced : PowerProfile.PowerSaver;
    }

    // ---------- actions ----------

    function lock(): void {
        Panels.lockRequested();
    }
    // area screenshot to ~/Pictures/Screenshots and the clipboard (like Print)
    function snip(): void {
        Quickshell.execDetached(["sh", "-c", 'sleep 0.25; mkdir -p ~/Pictures/Screenshots; f=~/Pictures/Screenshots/Screenshot_$(date +%Y%m%d_%H%M%S).png; grim -g "$(slurp)" "$f" && wl-copy < "$f" && notify-send -a Island -i "$f" "Screenshot saved" "Copied to the clipboard"']);
    }
}
