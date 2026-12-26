pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import Hyprstack.Config
import qs.components
import qs.utils
import qs.services
import qs.modules.bar.popouts as BarPopouts

Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen
    readonly property alias content: contentObject
    readonly property alias settingsMenu: contextMenu

    readonly property bool disabled: Strings.testRegexList(Config.bar.excludedScreens, screen.name)

    property string panelId: ""
    property bool atBottom: false
    property real thicknessOverride: 0
    property bool desktopFrame: true
    readonly property var activeWorkspace: Hypr.monitorFor(screen)?.activeWorkspace
    readonly property real revealDepth: disabled || fullscreen || Config.bar.persistent ? 0
        : Math.max(1, Math.min(5, Config.bar.revealPixels)) * Tokens.scale
    readonly property int clampedThickness: Math.ceil(Math.max(revealDepth, Config.border.minThickness * Tokens.scale, implicitHeight))
    readonly property real frameThickness: (desktopFrame && Tiling.desktopFrame ? (Config.border.thickness * Tokens.scale) : 0) * (1 - Hypr.stackingProgress)
    readonly property real topInset: implicitHeight
    readonly property real bottomInset: fullscreen ? 0 : frameThickness
    readonly property int padding: Math.max(Tokens.padding.small, (Config.border.thickness * Tokens.scale))
    readonly property real naturalHeight: thicknessOverride > 0 ? thicknessOverride : Tokens.sizes.bar.innerWidth + padding * 2
    readonly property real panelScale: Config.bar.height > 0
        ? Math.max(24, Math.min(112, Config.bar.height)) * Tokens.scale / Math.max(1, naturalHeight)
        : Math.max(0.65, Math.min(1.5, Config.bar.scale))
    readonly property int contentWidth: Math.round(naturalHeight * panelScale)
    readonly property int exclusiveZone: !disabled && Config.bar.persistent ? contentWidth : frameThickness
    readonly property bool emptyDesktop: !Config.bar.persistent && Config.bar.smartHide && !!activeWorkspace
        && !activeWorkspace.toplevels.values.some(t => !Hypr.isMinimized(t))
    readonly property bool shouldBeVisible: !fullscreen && !disabled && (Config.bar.persistent
        || screenState.bar || emptyDesktop || (Config.bar.showOnHover && (isHovered || hideGrace.running)))
    Timer { id: hideGrace; interval: 320 }
    onIsHoveredChanged: {
        if (isHovered || fullscreen || Config.bar.persistent) hideGrace.stop();
        else hideGrace.restart();
    }
    property bool isHovered
    property bool popoutHoverPaused
    property point lastHoverPosition
    property point pausedHoverPosition

    function openContext(x: real): void {
        const widget = contentObject.contextIdAt(x / panelScale);
        if (widget === "tasks") return;
        popouts.close();
        contextMenu.show(x, atBottom, widget);
    }

    function closeTray(): void {
        contentObject.closeTray();
    }

    function checkPopout(x: real, y: real): void {
        lastHoverPosition = Qt.point(x, y);
        if (popoutHoverPaused && x === pausedHoverPosition.x && y === pausedHoverPosition.y)
            return;
        popoutHoverPaused = false;
        contentObject.checkPopout(x / panelScale);
    }

    function resumePopoutHover(): void {
        popoutHoverPaused = false;
    }

    function handleWheel(x: real, angleDelta: point): void {
        contentObject.handleWheel(x / panelScale, angleDelta);
    }

    clip: true
    onActiveWorkspaceChanged: {
        popouts.close();
        pausedHoverPosition = lastHoverPosition;
        popoutHoverPaused = true;
    }
    onAtBottomChanged: {
        popouts.close();
        screenState.dashboard = false;
        screenState.launcher = false;
    }

    visible: height > frameThickness
    implicitWidth: parent?.width ?? 0
    implicitHeight: fullscreen ? 0 : frameThickness
    y: 0

    states: State {
        name: "visible"
        when: root.shouldBeVisible

        PropertyChanges {
            root.implicitHeight: root.contentWidth
        }
    }

    transitions: [
        Transition {
            from: ""
            to: "visible"

            Anim {
                target: root
                property: "implicitHeight"
            }
        },
        Transition {
            from: "visible"
            to: ""

            Anim {
                target: root
                property: "implicitHeight"
                type: Anim.Emphasized
            }
        }
    ]

    PanelContextMenu { id: contextMenu; anchor.item: root; panelId: root.panelId }
    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.DragThreshold
        onTapped: point => root.openContext(point.position.x)
    }

    Bar {
        id: contentObject
        surface: root.panelId ? "full" : BarPresets.surface

        // Render the compact panel at twice its final device resolution, then
        // downsample once. Directly shrinking thin symbol/Shape outlines loses
        // strokes; smooth mipmaps also cover fractional panel sizes.
        layer.enabled: root.panelScale < 1
        layer.textureSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio * 2),
                                   Math.ceil(root.contentWidth * Screen.devicePixelRatio * 2))
        layer.smooth: true
        layer.mipmap: true
        iconRasterScale: root.panelScale < 1 ? Math.max(1, root.panelScale * 2) : root.panelScale
        width: root.width / root.panelScale
        height: root.contentWidth / root.panelScale
        scale: root.panelScale
        transformOrigin: Item.TopLeft
        y: root.height - height * root.panelScale

        visible: root.shouldBeVisible
        opacity: 1
        screen: root.screen
        screenState: root.screenState
        popouts: root.popouts
        fullscreen: root.fullscreen
    }

}
