pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import qs.components
import qs.services

StyledRect {
    id: root
    required property string symbol
    property int tone: 0
    property bool emphasized: false
    property real extent: 42 * Tokens.scale
    implicitWidth: extent
    implicitHeight: extent
    readonly property real smallCorner: extent * 0.24
    readonly property real largeCorner: extent * 0.50
    topLeftRadius: emphasized || tone === 1 ? smallCorner : largeCorner
    topRightRadius: emphasized || tone === 2 ? largeCorner : smallCorner
    bottomRightRadius: emphasized || tone === 1 ? smallCorner : largeCorner
    bottomLeftRadius: tone === 0 && !emphasized ? smallCorner : largeCorner
    component Morph: Behavior {
        enabled: !GlobalConfig.appearance.reducedMotion
        Anim { type: Anim.FastSpatial }
    }
    Morph on topLeftRadius {}
    Morph on topRightRadius {}
    Morph on bottomRightRadius {}
    Morph on bottomLeftRadius {}
    color: tone === 1 ? Colours.palette.m3secondaryContainer
        : tone === 2 ? Colours.palette.m3tertiaryContainer : Colours.palette.m3primaryContainer
    MaterialIcon {
        anchors.centerIn: parent
        text: root.symbol
        color: root.tone === 1 ? Colours.palette.m3onSecondaryContainer
            : root.tone === 2 ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onPrimaryContainer
        fontStyle: root.extent >= 50 * Tokens.scale ? Tokens.font.icon.large : Tokens.font.icon.medium
        fill: root.emphasized ? 1 : 0
    }
}
