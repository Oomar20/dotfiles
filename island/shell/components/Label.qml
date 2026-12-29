import QtQuick
import qs

Text {
    property bool dim: false
    property bool strong: false
    property bool tabular: false

    // whole-pixel size, so whatever sits next to it lands on the pixel grid
    // (fractional text widths otherwise blur everything after them in a Row)
    width: Math.ceil(implicitWidth)
    height: Math.ceil(implicitHeight)
    // hinted glyphs, like GTK apps: crisper than Qt's default at small sizes
    renderType: Text.NativeRendering
    font.hintingPreference: Font.PreferFullHinting

    color: dim ? Theme.textDim : Theme.text
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    font.weight: strong ? Font.DemiBold : Font.Normal
    font.features: tabular ? { "tnum": 1 } : {}
    verticalAlignment: Text.AlignVCenter
}
