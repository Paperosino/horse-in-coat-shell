pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import qs.services

// Keep the final layout stable while its rounded surface grows from the source tile.
StyledRect {
    id: root
    required property bool expanded
    required property rect sourceRect
    required property real finalWidth
    required property real finalHeight
    property real progress: expanded ? 1 : 0
    readonly property real fraction: Math.min(1, Math.max(0, progress))
    default property alias contents: stage.data
    Behavior on progress { Anim { type: Anim.DefaultSpatial } }
    visible: expanded || progress > 0
    enabled: expanded
    x: sourceRect.x * (1 - fraction)
    y: sourceRect.y * (1 - fraction)
    width: sourceRect.width + (finalWidth - sourceRect.width) * fraction
    height: sourceRect.height + (finalHeight - sourceRect.height) * fraction
    color: Colours.palette.m3surfaceContainer
    radius: Tokens.rounding.large + (Tokens.rounding.extraLarge - Tokens.rounding.large) * fraction
    clip: fraction < 1
    opacity: Math.min(1, fraction * 5)

    property Item stageItem: Item {
        id: stage
        parent: root
        anchors.centerIn: parent
        width: root.finalWidth
        height: root.finalHeight
        opacity: Math.max(0, (root.fraction - 0.28) / 0.72)
        scale: 0.86 + 0.14 * root.fraction
    }
}
