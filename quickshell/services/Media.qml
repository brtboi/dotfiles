pragma Singleton
import Quickshell
import Quickshell.Services.Mpris
import QtQuick

// The "current" media player. Ranked: playing beats paused, then a local
// Spotify, and KDE Connect's mirrors of phone players come last (their
// identity is e.g. "Spotify - Pixel 9 Pro", which must not win over the
// real desktop Spotify). playerctld (a proxy that mirrors other players) is
// skipped so nothing shows up twice. Stopped players are ignored.
Singleton {
    id: root

    function isRemote(p) { return (p.dbusName ?? "").includes("kdeconnect"); }
    function score(p) {
        return (p.isPlaying ? 8 : 0)
             + (!isRemote(p) ? 4 : 0)
             + (/spotify/i.test(p.identity + " " + p.dbusName) ? 2 : 0);
    }

    readonly property var players: Mpris.players.values.filter(p => !(p.dbusName ?? "").includes("playerctld"))
    readonly property MprisPlayer player: players
        .filter(p => p.playbackState !== MprisPlaybackState.Stopped)
        .reduce((best, p) => best === null || score(p) > score(best) ? p : best, null)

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
