// A Bluetooth device just connected (headphones, speaker, controller...):
// the pill shows its name and battery for a few seconds. Also when a
// connected device's battery drops to 15% and 5%.
pragma Singleton
import Quickshell
import Quickshell.Bluetooth
import QtQuick

Singleton {
    id: root

    // { name, icon (FA code), battery (0..1 or -1), low (bool) } or null
    property var current: null

    function show(name: string, battery: real, kind: string, low: bool): void {
        current = { name: name, icon: iconFor(kind), battery: battery, low: low };
        hideTimer.restart();
    }

    function iconFor(kind: string): int {
        const k = kind || "";
        if (/headset|headphone/.test(k)) return 0xf025;   // headphones
        if (/speaker|audio/.test(k)) return 0xf028;       // volume-high
        if (/phone/.test(k)) return 0xf3cd;               // mobile
        if (/mouse/.test(k)) return 0xf8cc;               // computer-mouse
        if (/keyboard/.test(k)) return 0xf11c;            // keyboard
        if (/gaming|joystick/.test(k)) return 0xf11b;     // gamepad
        return 0xf293;                                    // bluetooth-b
    }

    Timer {
        id: hideTimer
        interval: 4500
        onTriggered: root.current = null
    }

    Instantiator {
        model: Bluetooth.devices
        delegate: QtObject {
            id: dev
            required property BluetoothDevice modelData
            property bool wasConnected: modelData.connected
            property int warned: 100
            readonly property Connections watch: Connections {
                target: dev.modelData
                function onConnectedChanged() {
                    const d = dev.modelData;
                    if (d.connected && !dev.wasConnected)
                        // battery arrives a moment after the connection
                        Qt.callLater(() => root.show(d.name || d.deviceName, d.batteryAvailable ? d.battery : -1, d.icon, false));
                    dev.wasConnected = d.connected;
                    dev.warned = 100;
                }
                function onBatteryChanged() {
                    const d = dev.modelData;
                    if (!d.connected || !d.batteryAvailable)
                        return;
                    const pct = Math.round(d.battery * 100);
                    if (root.current && root.current.name === (d.name || d.deviceName))
                        root.current = Object.assign({}, root.current, { battery: d.battery });
                    for (const level of [15, 5]) {
                        if (pct <= level && dev.warned > level) {
                            dev.warned = level;
                            root.show(d.name || d.deviceName, d.battery, d.icon, true);
                        }
                    }
                }
            }
        }
    }
}
