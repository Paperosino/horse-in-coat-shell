import QtQuick
import Hyprstack.Config
import qs.components
import qs.services

StyledRect {
    id: root

    enum ButtonType {
        Filled,
        Tonal,
        Text
    }

    property alias hintText: stateLayer.hintText
    property bool checked
    property alias disabled: stateLayer.disabled
    property bool isToggle
    property bool isRound: true

    property bool radiusMorph: true
    property alias shapeMorph: stateLayer.shapeMorph
    property bool fillWidth // For ButtonRow

    property font font: Tokens.font.body.small
    property int type: ButtonBase.Filled

    property real padding
    property real horizontalPadding: padding
    property real verticalPadding: padding

    readonly property alias pressed: stateLayer.pressed
    readonly property alias hovered: stateLayer.containsMouse
    readonly property alias stateLayer: stateLayer
    readonly property alias radiusAnim: radiusAnim

    property color activeColour
    property color inactiveColour
    property color activeOnColour
    property color inactiveOnColour
    property color disabledColour: Qt.alpha(Colours.palette.m3onSurface, 0.1)
    property color disabledOnColour: Qt.alpha(Colours.palette.m3onSurface, 0.38)

    property bool internalChecked
    property real shapeMorphExpansion: shapeMorph && pressed && !GlobalConfig.appearance.reducedMotion ? 24 * Tokens.scale : 0
    readonly property bool unavailable: disabled || !enabled
    readonly property color onColour: unavailable ? disabledOnColour : internalChecked ? activeOnColour : inactiveOnColour

    property real pressedRadius: Tokens.rounding.small
    property real checkedRadius: Tokens.rounding.medium
    property real defaultRadius: Tokens.rounding.large

    signal clicked

    onCheckedChanged: internalChecked = checked

    radius: {
        const normal = internalChecked ? checkedRadius : isRound
            ? (height || implicitHeight) / 2 * Math.min(1, Tokens.rounding.scale) : defaultRadius;
        return radiusMorph ? normal + (pressedRadius - normal) * Math.max(0, feedback.amount) : normal;
    }
    color: type === ButtonBase.Text ? "transparent" : unavailable ? disabledColour : internalChecked ? activeColour : inactiveColour

    // Make size required so we don't forget to set it
    required implicitWidth
    required implicitHeight

    transform: ButtonPress { id: feedback; input: stateLayer; down: stateLayer.motionPressed }
    StateLayer {
        id: stateLayer
        keyboardFocusable: true

        color: root.internalChecked ? root.activeOnColour : root.inactiveOnColour
        Accessible.checkable: root.isToggle
        Accessible.checked: root.isToggle && root.internalChecked
        onClicked: {
            if (root.isToggle)
                root.internalChecked = !root.internalChecked;
            root.clicked();
        }
    }

    Behavior on radius {
        enabled: feedback.amount === 0
        Anim {
            id: radiusAnim

            type: Anim.DefaultEffects
        }
    }

    Behavior on shapeMorphExpansion {
        Anim {
            type: Anim.FastSpatial
        }
    }
}
