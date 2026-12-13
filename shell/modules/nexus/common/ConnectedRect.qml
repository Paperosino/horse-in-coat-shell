import Hyprstack.Config
import QtQuick
import qs.components
import qs.services

StyledRect {
    property real pressAmount: 0
    // Exposed for content that uses the position within its group. Row
    // geometry stays consistent when neighbouring controls are filtered out.
    property bool first
    property bool last

    border.width: GlobalConfig.appearance.highContrast ? 1 * Tokens.scale : 0
    border.color: Colours.palette.m3outlineVariant
    color: Colours.tPalette.m3surfaceContainerHigh
    radius: Tokens.rounding.large + (Tokens.rounding.medium - Tokens.rounding.large) * Math.max(0, pressAmount)
}
