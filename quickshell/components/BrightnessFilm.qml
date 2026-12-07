import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// A grey film for a glass surface that darkens only where the background
// is too bright for white text, live. Put it right above the Glass (under
// any sheen, text or icons).
//
// niri blurs behind us and we can't touch its pixels, only paint over them,
// so this paints grey with a per-pixel alpha chosen from how bright niri's
// blur is there. That brightness comes from a live screen capture of our
// own area, from which shaders/film_map.frag subtracts what we drew (film +
// sheen) using last frame's map: it measures niri's blur, not itself, so it
// doesn't feed back. Before `live` (opening animation) it reads a snapshot
// taken before we were shown.
//
// Tuning: `knee` (background luminance where the film starts), `target`
// (max luminance after the film), `maxFilm` (cap on the film's alpha).
// Shaders: shaders/*.frag.in, rebuilt with shaders/build.sh.
Item {
    id: root

    required property var screen
    property rect area: Qt.rect(0, 0, 1, 1)   // our rect on the screen, logical px
    property real radius: 28
    property bool live: false                 // true once nothing moves
    // Sheen drawn over us (white alpha at the top / middle, 0 at the bottom).
    property real sheenTop: 0.10
    property real sheenMid: 0.02

    property real knee: 0.38
    property real target: 0.45
    property real maxFilm: 0.9
    property color grey: Theme.glassTint
    readonly property real greyLum: 0.2126 * grey.r + 0.7152 * grey.g + 0.0722 * grey.b

    function capture() { if (screen) snap.captureFrame(); }

    // Hidden sources: the screen before we appeared, and the screen live.
    ScreencopyView {
        id: snap
        width: root.screen?.width ?? 0
        height: root.screen?.height ?? 0
        captureSource: root.screen
        live: false
        paintCursor: false
    }
    ScreencopyView {
        id: liveShot
        width: root.screen?.width ?? 0
        height: root.screen?.height ?? 0
        captureSource: root.screen
        live: root.live
        paintCursor: false
    }
    ShaderEffectSource {
        id: snapSrc
        sourceItem: snap
        sourceRect: root.area
        hideSource: true
        mipmap: true
        visible: false
    }
    ShaderEffectSource {
        id: liveSrc
        sourceItem: liveShot
        sourceRect: root.area
        hideSource: true
        mipmap: true
        visible: false
    }

    // Brightness map: 64x8, fed back into itself.
    ShaderEffect {
        id: map
        width: 64
        height: 8
        property var capTex: liveSrc
        property var snapTex: snapSrc
        property var prevTex: mapLoop
        property real live: root.live && liveShot.hasContent ? 1 : 0
        property real knee: root.knee
        property real target: root.target
        property real maxFilm: root.maxFilm
        property real greyLum: root.greyLum
        property real sheenTop: root.sheenTop
        property real sheenMid: root.sheenMid
        property real lod: 5
        property real follow: 0.5
        fragmentShader: Qt.resolvedUrl("../shaders/film_map.frag.qsb")
    }
    ShaderEffectSource {
        id: mapLoop
        sourceItem: map
        hideSource: true
        recursive: true
        live: true
        textureSize: Qt.size(64, 8)
        smooth: true
        visible: false
    }

    ShaderEffect {
        anchors.fill: parent
        property var mapTex: mapLoop
        property real knee: root.knee
        property real target: root.target
        property real maxFilm: root.maxFilm
        property real greyLum: root.greyLum
        property real radius: root.radius
        property size size: Qt.size(width, height)
        property color grey: root.grey
        fragmentShader: Qt.resolvedUrl("../shaders/film.frag.qsb")
    }
}
