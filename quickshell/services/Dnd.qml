pragma Singleton
import Quickshell
import QtQuick

// Do Not Disturb: notifications still arrive (in the bell's history) but
// don't pop up, except critical ones. See Notifs.qml.
Singleton {
    property bool enabled: false
    function toggle() { enabled = !enabled; }
}
