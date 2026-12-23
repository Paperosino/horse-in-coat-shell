import Hyprstack.Config
import QtQuick
import qs.components
import qs.services

StyledRect {
    id: root
    property real pressAmount: 0
    // Public manual hints preserved untouched for custom bindings.
    property bool first
    property bool last
    // Managed solely by SettingsCard for visible contiguous runs; never
    // overwrites first/last bindings.
    property bool grouped: false
    property bool autoFirst: true
    property bool autoLast: true
    readonly property bool settingsRow: true
    readonly property real outerRadius: Tokens.rounding.large + (Tokens.rounding.medium - Tokens.rounding.large) * Math.max(0, pressAmount)
    readonly property real innerRadius: Tokens.rounding.extraSmall + (Tokens.rounding.small - Tokens.rounding.extraSmall) * Math.max(0, pressAmount)
    readonly property real topEdgeRadius: (!grouped || autoFirst) ? outerRadius : innerRadius
    readonly property real bottomEdgeRadius: (!grouped || autoLast) ? outerRadius : innerRadius

    border.width: GlobalConfig.appearance.highContrast ? 1 * Tokens.scale : 0
    border.color: Colours.palette.m3outlineVariant
    color: Colours.tPalette.m3surfaceContainerHigh
    radius: outerRadius
    topLeftRadius: topEdgeRadius
    topRightRadius: topEdgeRadius
    bottomLeftRadius: bottomEdgeRadius
    bottomRightRadius: bottomEdgeRadius
}
