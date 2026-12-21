pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.Config
import qs.services

// The tile, surface and detail share a single reversible geometry timeline.
Rectangle {
    id: root
    required property bool expanded
    required property Item sourceTile
    required property Item sourceFace
    property Item destination
    required property rect sourceRect
    required property real finalWidth
    required property real finalHeight
    default property alias contents: stage.data

    property real progress: expanded ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: GlobalConfig.appearance.reducedMotion ? 0 : (root.expanded ? 480 : 380)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.22, 0.02, 0.12, 1, 1, 1]
        }
    }
    readonly property real fraction: Math.min(1, Math.max(0, progress))
    readonly property bool moving: fraction > 0 && fraction < 1
    readonly property real arc: 4 * fraction * (1 - fraction)
    readonly property real horizontal: fraction + 0.055 * arc
    readonly property real vertical: fraction
    readonly property real blend: smoothStep(0.18, 0.78)
    readonly property color initialColor: (sourceTile as Rectangle)?.color ?? Colours.palette.m3surfaceContainerHigh
    readonly property color finalColor: Colours.palette.m3surfaceContainer
    function smoothStep(start: real, end: real): real {
        const t = Math.max(0, Math.min(1, (fraction - start) / (end - start)));
        return t * t * (3 - 2 * t);
    }
    visible: expanded || progress > 0
    enabled: expanded
    x: sourceRect.x * (1 - horizontal)
    y: sourceRect.y * (1 - vertical)
    width: sourceRect.width + (finalWidth - sourceRect.width) * horizontal
    height: sourceRect.height + (finalHeight - sourceRect.height) * vertical
    color: Qt.rgba(initialColor.r + (finalColor.r - initialColor.r) * blend,
                   initialColor.g + (finalColor.g - initialColor.g) * blend,
                   initialColor.b + (finalColor.b - initialColor.b) * blend, 1)
    radius: ((sourceTile as Rectangle)?.radius ?? Tokens.rounding.large) * (1 - fraction)
        + Tokens.rounding.extraLarge * fraction + Tokens.spacing.medium * arc

    // Only sample the live tile during the handoff. No texture survives at rest.
    property Loader preview: Loader {
        parent: root
        active: root.visible && root.fraction < (root.destination ? 0.91 : 0.54) && !!root.sourceFace
        width: root.sourceFace?.width ?? 0
        height: root.sourceFace?.height ?? 0
        readonly property real travel: root.smoothStep(0.02, 0.62)
        readonly property point offset: {
            const item = root.destination;
            if (!active || !item) return Qt.point(0,0);
            const center = item.mapToItem(stage, item.width/2, item.height/2);
            return Qt.point((center.x-stage.width/2)*stage.scale, (center.y-stage.height/2)*stage.scale);
        }
        x: (root.width-width)/2 + offset.x*travel
        y: (root.height-height)/2 + offset.y*travel
        opacity: 1 - (root.destination ? root.smoothStep(0.72,0.91) : root.smoothStep(0.24,0.54))
        scale: root.destination ? 1 + (stage.scale - 1) * travel : Math.min(1 + 0.24 * root.fraction, root.width / Math.max(1,width), root.height / Math.max(1,height))
        sourceComponent: ShaderEffectSource {
            sourceItem: root.sourceFace
            hideSource: true
            smooth: true
        }
    }

    // Crossfade the matching content only once it has reached its slot.
    property Binding handoff: Binding {
        target: root.destination ?? null
        property: "opacity"
        when: !!root.destination && root.moving
        value: root.smoothStep(0.72, 0.91)
    }

    property Item stageItem: Item {
        id: stage
        parent: root
        anchors.centerIn: parent
        width: root.finalWidth
        height: root.finalHeight
        // Uniform containment preserves glyph proportions at every aspect ratio.
        scale: root.moving ? Math.min(root.width / Math.max(1,width), root.height / Math.max(1,height)) : 1
        opacity: root.destination ? root.smoothStep(0.36, 0.81) : root.smoothStep(0.28, 0.68)
        layer.enabled: root.moving && opacity > 0
        layer.smooth: true
    }
}
