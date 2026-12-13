import Hyprstack.Config
import QtQuick
import qs.components
import qs.services

StyledRect {
    property real pressAmount: 0
    function corner(outside: bool): real {
        const resting = outside ? Tokens.rounding.largeIncreased : Tokens.rounding.small;
        return resting + (Tokens.rounding.small - resting) * Math.max(0, pressAmount);
    }
    property bool first
    property bool last

    border.width: GlobalConfig.appearance.highContrast ? 1 * Tokens.scale : 0
    border.color: Colours.palette.m3outlineVariant
    color: Colours.tPalette.m3surfaceContainerHigh
    topLeftRadius: corner(first)
    topRightRadius: corner(first)
    bottomLeftRadius: corner(last)
    bottomRightRadius: corner(last)
}
