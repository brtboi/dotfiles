import QtQuick
import "../services"

// Text in the shell's UI font.
Text {
    property bool secondary: false
    color: secondary ? Colors.surfaceVariantText : Colors.surfaceText
    font.family: Theme.font
    font.pixelSize: secondary ? Theme.fontSize - 1 : Theme.fontSize
    font.weight: secondary ? Font.Normal : Font.Medium
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
