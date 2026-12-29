// Text in the bar and the pill. Words are in Adwaita Sans: Inter without
// Inter's own hinting, which leaves grey edges on every upright. Numbers
// (tabular) are in a font of their own (Theme.numberFont) whose digits are all
// the same width without spreading out, heavy enough to fill whole pixels.
import QtQuick
import qs

Label {
    property bool small: false

    // brighter than dim text in panels: thin letters need the contrast
    color: dim ? Qt.tint(Theme.textDim, Qt.alpha(Theme.text, 0.5)) : Theme.text
    font.family: tabular ? Theme.numberFont : Theme.barFont
    font.weight: tabular ? Theme.numberWeight : strong ? Font.DemiBold : Font.Normal
    font.pixelSize: small ? Theme.barFontSmall : Theme.barFontSize
}
