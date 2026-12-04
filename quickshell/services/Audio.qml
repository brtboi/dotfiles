pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

// Output-device helpers shared by the control center.
Singleton {
    // Local hardware outputs only. Network sinks (AirPlay "raop_sink.*",
    // discovered automatically on shared networks) belong to other people's
    // devices, so they're left out.
    readonly property var sinks: Pipewire.nodes.values
        .filter(n => n.isSink && !n.isStream && n.audio && !(n.name ?? "").startsWith("raop_sink"))
        .sort((a, b) => (b === Pipewire.defaultAudioSink) - (a === Pipewire.defaultAudioSink))

    // "Alder Lake PCH-P High Definition Audio Controller Speaker" -> "Speaker"
    function shortName(n) {
        if (!n) return "";
        let d = n.description || n.nickname || n.name || "";
        const i = d.indexOf("Audio Controller ");
        if (i >= 0) d = d.slice(i + "Audio Controller ".length);
        return d.replace(/ Output \(Stereo\)$/, "").replace(/ \(Stereo\)$/, "");
    }

    function icon(n) {
        const d = ((n?.description ?? "") + " " + (n?.name ?? "")).toLowerCase();
        if (d.includes("headphone") || d.includes("headset") || d.includes("bluez")) return "headphones";
        if (d.includes("hdmi") || d.includes("displayport")) return "tv";
        return "speaker";
    }
}
