pragma Singleton
import Quickshell
import Quickshell.Services.Mpris
import QtQuick

// The "current" media player: Spotify if it's running, otherwise whatever
// is playing, otherwise the first player. playerctld (a proxy that mirrors
// other players) is skipped so nothing shows up twice.
Singleton {
    id: root

    readonly property var players: Mpris.players.values.filter(p => !(p.dbusName ?? "").includes("playerctld"))
    readonly property MprisPlayer player:
        players.find(p => /spotify/i.test(p.identity + " " + p.dbusName) && p.playbackState !== MprisPlaybackState.Stopped)
        ?? players.find(p => p.isPlaying)
        ?? players.find(p => p.playbackState === MprisPlaybackState.Paused)
        ?? null

    readonly property string title: player?.trackTitle || player?.identity || ""
    readonly property string artist: player?.trackArtist ?? ""
    // Seconds; MPRIS doesn't push position updates, so poll while playing.
    readonly property real position: player?.position ?? 0
    readonly property real length: player?.lengthSupported ? player.length : 0

    Timer {
        interval: 1000
        repeat: true
        running: root.player?.isPlaying ?? false
        onTriggered: root.player.positionChanged()
    }

    function fmt(s) {
        s = Math.max(0, Math.floor(s));
        const m = Math.floor(s / 60), r = s % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }
}
