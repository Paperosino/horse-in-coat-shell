import QtQuick
import QtQuick.Shapes
import Hyprstack
import Hyprstack.Config
import qs.services

MouseArea {
    id: root

    property string hintText: ""
    property bool disabled
    property bool showHoverBackground: true
    property bool keyPressPulse
    readonly property bool motionPressed: pressed || manualPressOverride || keyPressPulse

    function activateButton(): void {
        if (!enabled || !visible) return;
        if (!GlobalConfig.appearance.reducedMotion) press(width / 2, height / 2);
        keyPressPulse = true;
        keyPressPulse = false;
        clicked(null);
    }

    property bool manualPressOverride
    property bool manualHoverOverride
    readonly property alias rect: base

    property bool shapeMorph
    property real stateOpacity: containsMouse || manualHoverOverride ? 0.08 : 0

    property real pressX: width / 2
    property real pressY: height / 2
    property real circleRadius

    property alias color: base.color
    property alias radius: base.radius
    property alias topLeftRadius: base.topLeftRadius
    property alias topRightRadius: base.topRightRadius
    property alias bottomLeftRadius: base.bottomLeftRadius
    property alias bottomRightRadius: base.bottomRightRadius

    readonly property real endRadius: {
        const d1 = distSq(0, 0);
        const d2 = distSq(width, 0);
        const d3 = distSq(0, height);
        const d4 = distSq(width, height);
        return (Math.sqrt(Math.max(d1, d2, d3, d4)) + (shapeMorph ? 24 : 0)) * 1.3;
    }
    property real endRadiusAtPress

    function distSq(x: real, y: real): real {
        return (pressX - x) ** 2 + (pressY - y) ** 2;
    }

    function clamp(r: real): real {
        return Math.max(0, Math.min(r, width / 2, height / 2));
    }

    function press(x: real, y: real): void {
        if (GlobalConfig.appearance.reducedMotion) return;
        pressX = x;
        pressY = y;
        fadeAnim.complete();
        circleRadius = 0;
        circle.opacity = 0.1;
        rippleAnim.restart();
        endRadiusAtPress = endRadius;
    }

    property bool keyboardFocusable: false
    // Qt skips hidden and disabled items during traversal. Keep Tab eligibility
    // stable while a closing popup still owns the active focus item.
    activeFocusOnTab: keyboardFocusable
    Accessible.role: Accessible.Button
    readonly property var controlOwner: parent
    Accessible.name: root.parent?.Accessible.name || controlOwner?.text || controlOwner?.label?.text || ""
    Accessible.focusable: keyboardFocusable && !disabled
    Accessible.focused: activeFocus
    Accessible.onPressAction: root.activateButton()
    Keys.onPressed: event => {
        if (!keyboardFocusable || ![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return;
        event.accepted = true;
        if (!event.isAutoRepeat) activateButton();
    }

    ShellHint {
        message: root.hintText
        showing: root.enabled && !root.motionPressed && (root.containsMouse || root.activeFocus)
    }

    ControlFocusRing {
        visible: root.keyboardFocusable && root.activeFocus && root.enabled
        radius: root.radius
        border.color: root.color
    }

    anchors.fill: parent
    enabled: !disabled
    cursorShape: disabled ? undefined : Qt.PointingHandCursor
    hoverEnabled: true

    onPressed: e => press(e.x, e.y)
    onReleased: if (ShellState.audibleButtons && !ShellState.privateInput && containsMouse)
        ShellState.buttonReleased()

    onPressedChanged: {
        if (!(pressed || manualPressOverride) && !rippleAnim.running && circle.opacity > 0)
            fadeAnim.start();
    }

    onManualPressOverrideChanged: {
        if (!(pressed || manualPressOverride) && circleRadius > endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    onCircleRadiusChanged: {
        if (!(pressed || manualPressOverride) && circleRadius > endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    Anim {
        id: rippleAnim

        alwaysRunToEnd: true
        target: root
        property: "circleRadius"
        to: root.endRadius
        easing: Tokens.anim.standard
        duration: GlobalConfig.appearance.reducedMotion ? 0 : Tokens.anim.durations.expressiveSlowEffects * 2
    }

    Anim {
        id: fadeAnim

        target: circle
        property: "opacity"
        to: 0
        type: Anim.SlowEffects
    }

    StyledRect {
        id: base

        anchors.fill: parent
        opacity: root.enabled ? ((root.motionPressed || root.activeFocus) && GlobalConfig.appearance.reducedMotion ? 0.16 : root.stateOpacity) : 0
        color: Colours.palette.m3onSurface
        // Pick up radius from parent if it has one (parent can be anything with radius props)

        radius: root.controlOwner?.radius ?? 0
        topLeftRadius: root.controlOwner?.topLeftRadius ?? radius ?? 0
        topRightRadius: root.controlOwner?.topRightRadius ?? radius ?? 0
        bottomLeftRadius: root.controlOwner?.bottomLeftRadius ?? radius ?? 0
        bottomRightRadius: root.controlOwner?.bottomRightRadius ?? radius ?? 0

    }

    Shape {
        id: circle

        anchors.fill: parent
        opacity: 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: base.color
            fillGradient: RadialGradient {
                centerX: root.pressX
                centerY: root.pressY
                centerRadius: root.circleRadius
                focalX: centerX
                focalY: centerY

                GradientStop {
                    position: 0
                    color: Qt.alpha(base.color, 1)
                }
                GradientStop {
                    position: CUtils.clamp(1 - 0.2 * root.endRadius / Math.max(1, root.circleRadius), 0.01, 0.99)
                    color: Qt.alpha(base.color, 1)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(base.color, CUtils.clamp((root.circleRadius / Math.max(1, root.endRadius) - 0.9) / 0.1, 0, 1))
                }
            }

            startX: root.clamp(base.topLeftRadius)
            startY: 0

            PathLine {
                x: root.width - root.clamp(base.topRightRadius)
                y: 0
            }
            PathArc {
                relativeX: root.clamp(base.topRightRadius)
                relativeY: root.clamp(base.topRightRadius)
                radiusX: root.clamp(base.topRightRadius)
                radiusY: root.clamp(base.topRightRadius)
            }
            PathLine {
                x: root.width
                y: root.height - root.clamp(base.bottomRightRadius)
            }
            PathArc {
                relativeX: -root.clamp(base.bottomRightRadius)
                relativeY: root.clamp(base.bottomRightRadius)
                radiusX: root.clamp(base.bottomRightRadius)
                radiusY: root.clamp(base.bottomRightRadius)
            }
            PathLine {
                x: root.clamp(base.bottomLeftRadius)
                y: root.height
            }
            PathArc {
                relativeX: -root.clamp(base.bottomLeftRadius)
                relativeY: -root.clamp(base.bottomLeftRadius)
                radiusX: root.clamp(base.bottomLeftRadius)
                radiusY: root.clamp(base.bottomLeftRadius)
            }
            PathLine {
                x: 0
                y: root.clamp(base.topLeftRadius)
            }
            PathArc {
                x: root.clamp(base.topLeftRadius)
                y: 0
                radiusX: root.clamp(base.topLeftRadius)
                radiusY: root.clamp(base.topLeftRadius)
            }
        }
    }

    Behavior on stateOpacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
