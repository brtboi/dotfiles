import Quickshell
import Quickshell.Wayland
import QtQuick
import "../services"

// An even grey film over a glass surface, on when the background behind it
// is mostly light, so white text stays readable. Put it right above the
// Glass (under any sheen, text or icons).
//
// Decided once per open from a snapshot taken just before we're shown
// (capture()): a shader marks light pixels, the GPU averages them with
// mipmaps, and if more than `threshold` of the area is light the film is
// on. It's static on purpose: niri's blur underneath stays live, and a
// film that chased moving content would always lag behind it.
//
// Tuning: `light` (luminance that counts as light), `threshold` (fraction
// of the area), `film` (alpha when on). Shaders: shaders/film_*.frag.in,
// rebuilt with shaders/build.sh.
Item {
    id: root

    required property var screen
    property rect area: Qt.rect(0, 0, 1, 1)   // our rect on the screen, logical px
    property real radius: 28

    property real light: 0.6
    property real threshold: 0.35
    property real film: 0.5
    property color grey: Theme.glassTint

    function capture() { if (screen) snap.captureFrame(); }

    // Hidden: the snapshot, its light/dark mask, and the mask's average.
    ScreencopyView {
        id: snap
        width: root.screen?.width ?? 0
        height: root.screen?.height ?? 0
        captureSource: root.screen
        live: false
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
    ShaderEffect {
        id: mask
        width: 64
        height: 8
        property var snapTex: snapSrc
        property real light: root.light
        property real lod: 3
        fragmentShader: Qt.resolvedUrl("../shaders/film_mask.frag.qsb")
    }
    ShaderEffectSource {
        id: maskSrc
        sourceItem: mask
        hideSource: true
        mipmap: true
        textureSize: Qt.size(64, 8)
        visible: false
    }

    ShaderEffect {
        anchors.fill: parent
        property var maskTex: maskSrc
        property real threshold: root.threshold
        property real film: root.film
        property real radius: root.radius
        property size size: Qt.size(width, height)
        property color grey: root.grey
        fragmentShader: Qt.resolvedUrl("../shaders/film_even.frag.qsb")
    }
}
