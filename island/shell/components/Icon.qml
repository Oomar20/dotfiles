// A Font Awesome 6 glyph by code point (solid, or the brands font).
import QtQuick
import qs

Text {
    property int code: 0xf128
    property real size: Theme.fontSize
    property bool brand: false

    text: String.fromCodePoint(code)
    width: Math.ceil(implicitWidth)
    height: Math.ceil(implicitHeight)
    renderType: Text.NativeRendering
    font.hintingPreference: Font.PreferFullHinting
    font.family: brand ? "Font Awesome 6 Brands" : Theme.iconFont
    font.weight: brand ? Font.Normal : Font.Black
    font.pixelSize: size
    color: Theme.text
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
