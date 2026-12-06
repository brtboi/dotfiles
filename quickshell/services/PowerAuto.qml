pragma Singleton
import Quickshell
import Quickshell.Services.UPower
import QtQuick

// Power mode follows the charger: Performance when plugged in, Power Saver
// on battery. Switches on plug/unplug (and when the shell starts); picking
// a mode by hand (battery click, control center) holds until the next
// plug/unplug.
Singleton {
    id: root

    property bool enabled: true
    // UPower.onBattery read through a plain name ("onX" is a handler name in QML).
    readonly property bool battery: UPower.onBattery

    function apply() {
        if (!enabled) return;
        if (battery) PowerProfiles.profile = PowerProfile.PowerSaver;
        else PowerProfiles.profile = PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.Balanced;
    }

    onBatteryChanged: apply()
    Component.onCompleted: apply()
}
