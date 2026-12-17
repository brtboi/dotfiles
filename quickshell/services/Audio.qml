pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

// PipeWire helpers shared by the bar and control center.
Singleton {
    id: root

    function cls(n) { return n?.properties?.["media.class"] ?? ""; }
    function isNetwork(n) { return (n?.name ?? "").startsWith("raop_sink"); }

    // Local hardware outputs. Network sinks (AirPlay "raop_sink.*",
    // discovered automatically on shared networks) belong to other people's
    // devices, so they're left out.
    readonly property var sinks: Pipewire.nodes.values
        .filter(n => n.isSink && !n.isStream && n.audio && !isNetwork(n))
        .sort((a, b) => (b === Pipewire.defaultAudioSink) - (a === Pipewire.defaultAudioSink))

    // Node properties (app name, media.class...) are only filled in for
    // tracked nodes, so track every stream (+ inputs) and classify streams
    // by their real media.class.
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream)
    PwObjectTracker { objects: root.streams.concat(root.sources) }

    // Microphones / inputs (not monitors of outputs).
    readonly property var sources: Pipewire.nodes.values
        .filter(n => !n.isStream && !n.isSink && n.audio)

    // Apps currently playing sound (one entry per stream).
    readonly property var apps: streams.filter(n => cls(n) === "Stream/Output/Audio" && n.audio)

    // Apps currently recording audio. Level meters that only watch an
    // output (stream.monitor) don't count as using the microphone.
    readonly property var recorders: streams
        .filter(n => cls(n) === "Stream/Input/Audio")
        .filter(n => n.properties?.["stream.monitor"] !== "true" && !/monitor|peak/i.test(n.name ?? ""))
        // Recording what's playing (an output's monitor, e.g. cava for the
        // bar's spectrum) isn't the microphone.
        .filter(n => String(n.properties?.["stream.capture.sink"]) !== "true"
                     && !/\.monitor$/.test(n.properties?.["target.object"] ?? ""))

    // Apps using a camera through PipeWire (portal/Firefox/OBS etc.).
    readonly property var cameraStreams: streams.filter(n => cls(n) === "Stream/Input/Video")

    function appName(n) {
        const p = n?.properties ?? {};
        return p["application.name"] || p["application.process.binary"] || n?.description || n?.name || "App";
    }

    function appIcon(n) {
        const p = n?.properties ?? {};
        const guess = p["application.icon-name"] || p["application.process.binary"] || (p["application.name"] ?? "").toLowerCase();
        const entry = guess ? DesktopEntries.heuristicLookup(guess) : null;
        return Quickshell.iconPath(entry?.icon || guess || "audio-x-generic", "audio-x-generic");
    }

    // "Alder Lake PCH-P High Definition Audio Controller Speaker" -> "Speaker"
    function shortName(n) {
        if (!n) return "";
        let d = n.description || n.nickname || n.name || "";
        const i = d.indexOf("Audio Controller ");
        if (i >= 0) d = d.slice(i + "Audio Controller ".length);
        return d.replace(/ Output \(Stereo\)$/, "").replace(/ \(Stereo\)$/, "").replace(/ Mono Microphone$/, " Microphone");
    }

    // Material icon for an output/input device.
    function icon(n) {
        const p = n?.properties ?? {};
        const d = [(n?.description ?? ""), (n?.name ?? ""), p["device.form-factor"] ?? "", p["device.icon-name"] ?? ""]
            .join(" ").toLowerCase();
        if (cls(n) === "Audio/Source") return d.includes("headset") ? "headset_mic" : "mic";
        if (/earbud|buds|airpods|in-ear|hands-free/.test(d)) return "earbuds";
        if (d.includes("headset")) return "headset_mic";
        if (d.includes("headphone") || d.includes("bluez")) return "headphones";
        if (d.includes("hdmi") || d.includes("displayport")) return "tv";
        return "speaker";
    }
}
