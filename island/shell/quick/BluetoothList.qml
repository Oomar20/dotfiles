// Paired devices first (click to connect or disconnect), then nearby ones
// found while this list is open (click to pair).
import Quickshell.Bluetooth
import QtQuick
import qs
import qs.components

Column {
    id: root
    property var adapter: null
    spacing: 2

    readonly property var devices: !adapter ? [] : adapter.devices.values
        // nearby devices without a real name show their address; skip those
        .filter(d => d.paired || (d.name && !/^([0-9A-F]{2}[-:]){5}[0-9A-F]{2}$/i.test(d.name)))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
        .slice(0, 10)

    function glyph(icon: string): int {
        if (/video|display|tv/.test(icon)) return 0xf26c;
        if (/headset|headphone|audio/.test(icon)) return 0xf025;
        if (/phone/.test(icon)) return 0xf3cd;
        if (/mouse/.test(icon)) return 0xf8cc;
        if (/keyboard/.test(icon)) return 0xf11c;
        if (/game|joystick/.test(icon)) return 0xf11b;
        if (/computer/.test(icon)) return 0xf109;
        return 0xf293;
    }

    Label {
        visible: root.devices.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        topPadding: 8
        bottomPadding: 8
        text: !root.adapter ? "No Bluetooth adapter" : root.adapter.enabled ? "Looking for devices…" : "Bluetooth is off"
        dim: true
    }

    Repeater {
        model: root.devices
        ListRow {
            required property var modelData
            width: root.width
            icon: root.glyph(modelData.icon)
            text: modelData.name || modelData.address
            detail: modelData.connected ? "Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")
                : modelData.pairing ? "Pairing…" : modelData.paired ? "Paired" : "Nearby · click to pair"
            checked: modelData.connected
            busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
            onClicked: {
                if (modelData.connected)
                    modelData.disconnect();
                else if (modelData.paired)
                    modelData.connect();
                else {
                    modelData.trusted = true;
                    modelData.pair();
                }
            }
        }
    }
}
