import QtQuick
import Hyprstack.Config
import qs.services

// Keep the indicator inside the hit area so clipped rows retain all four edges.
Rectangle {
    anchors.fill: parent
    z: 1
    color: "transparent"
    radius: Tokens.rounding.small
    border.width: Math.max(2, 2 * Tokens.scale)
    border.color: Colours.palette.m3primary
}
