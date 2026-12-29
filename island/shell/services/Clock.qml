pragma Singleton
import Quickshell
import QtQuick

Singleton {
    readonly property date date: clock.date

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
}
