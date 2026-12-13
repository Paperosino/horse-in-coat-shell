pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config

// Visual feedback only. Keep the layout and neighbours in place, and limit
// the horizontal inset on wide rows to a few logical pixels per edge.
Scale {
    id: root
    required property MouseArea input
    property Item surface: input.parent
    property bool down: input.pressed
    readonly property bool activePress: down && input.enabled && input.visible
    readonly property real amount: spring.enabled ? spring.value : 0
    readonly property MotionSpring spring: MotionSpring {
        stiffness: 650
        damping: 0.67
        enabled: !GlobalConfig.appearance.reducedMotion
    }

    onActivePressChanged: {
        // A tap can finish before Qt renders the first frame.
        if (!activePress && spring.enabled && input.visible && input.enabled)
            spring.value = Math.max(0.55, spring.value);
        spring.target = activePress ? 1 : 0;
    }

    origin.x: (surface?.width ?? 0) / 2
    origin.y: (surface?.height ?? 0) / 2
    xScale: 1 - amount * Math.min(0.064, 3 * Tokens.scale / Math.max(1, origin.x))
    yScale: 1 - amount * Math.min(0.09, 2 * Tokens.scale / Math.max(1, origin.y))
}
