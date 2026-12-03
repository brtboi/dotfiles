import QtQuick
import "../services"

// A Material Symbols Rounded glyph, addressed by ligature name ("wifi", "settings", ...).
Text {
    id: root

    property string icon: ""
    property real size: 16
    property real fill: 0          // 0 = outlined, 1 = filled
    property int weight: 400

    text: icon
    color: Colors.surfaceText
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill, "wght": weight, "opsz": 20, "GRAD": 0 })
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter

    Behavior on fill { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: 200 } }
}
