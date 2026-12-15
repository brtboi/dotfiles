import QtQuick
import "../services"

// A Material Symbols Rounded glyph, addressed by ligature name ("wifi",
// "settings", ...). The item is exactly `size` × `size`, the glyph's own
// design box, so `anchors.centerIn` centers the icon itself.
//
// Why the offset: the font's line box is 1.2 em tall (ascent 1.1 em,
// descent 0.1 em) while every icon is drawn in the 1 em square just above
// the baseline, so the glyph sits 0.1 em below the top of a plain Text.
// We place it there exactly and render with Qt's own rasterizer, because
// native hinting snaps the glyph to the pixel grid and nudges it off center
// at fractional scales.
Item {
    id: root

    property string icon: ""
    property real size: 16
    property real fill: 0          // 0 = outlined, 1 = filled
    property int weight: 400
    property bool animateFill: true  // false: fill snaps (half-filled frames look broken)
    property color color: Colors.surfaceText

    implicitWidth: size
    implicitHeight: size

    Text {
        x: (root.width - root.size) / 2
        y: (root.height - root.size) / 2 - root.size * 0.1
        width: root.size
        height: root.size * 1.2
        text: root.icon
        color: root.color
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.size
        font.variableAxes: ({ "FILL": root.fill, "wght": root.weight, "opsz": 20, "GRAD": 0 })
        font.hintingPreference: Font.PreferNoHinting
        // Filled glyphs are built from overlapping shapes, which Qt's own
        // rasterizer draws with gaps (even-odd fill); FreeType fills them
        // whole, so filled icons go through it.
        renderType: root.fill > 0 ? Text.NativeRendering : Text.QtRendering
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignTop
    }

    Behavior on fill { enabled: root.animateFill; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: 200 } }
}
