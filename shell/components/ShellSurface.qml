pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import qs.services

// Insets and spacing belong to the surface, so nested controls can share
// the same text baseline without repeating the outer padding.
StyledRect {
    property bool dialog: false
    readonly property real inset: dialog ? Tokens.padding.extraLarge : Tokens.padding.large
    readonly property real gap: Tokens.spacing.medium
    radius: dialog ? Tokens.rounding.extraLarge : Tokens.rounding.large
    color: dialog ? Colours.palette.m3surfaceContainerLow : Colours.tPalette.m3surfaceContainer
    border.width: dialog ? Tokens.scale : 0
    border.color: Colours.palette.m3outlineVariant
}
