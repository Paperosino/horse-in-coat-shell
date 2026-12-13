pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Hyprstack.Blobs
import Hyprstack.Config
import qs.components
import qs.components.containers
import qs.services
import qs.modules.bar

StyledWindow {
    id: root

    readonly property alias bar: bar
    readonly property alias surfaceManager: surfaces
    readonly property alias interactionWrapper: interactions

    required property ShellScreen targetScreen
    screen: targetScreen
    readonly property ScreenState screenState: ShellState.forScreen(targetScreen)

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property bool hasSpecialWorkspace: (monitor?.lastIpcObject.specialWorkspace?.name.length ?? 0) > 0
    readonly property bool hasFullscreenOnNormalWs: monitor?.activeWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false
    readonly property bool hasFullscreen: {
        if (hasSpecialWorkspace) {
            const specialName = monitor?.lastIpcObject.specialWorkspace?.name;
            if (!specialName)
                return false;
            const specialWs = Hypr.workspaces.values.find(ws => ws.name === specialName);
            return specialWs?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false;
        }
        return hasFullscreenOnNormalWs;
    }

    property real fsTransitionProg: hasFullscreen ? 1 : 0
    readonly property real sdfBorderOffset: 2 * fsTransitionProg // SDFs joins are not exact, so offset by 2px to ensure nothing shows
    readonly property real borderThickness: (Tiling.desktopFrame ? (contentItem.Config.border.thickness * contentItem.Tokens.scale) : 0) * (1 - fsTransitionProg) * (1 - Hypr.stackingProgress)
    readonly property real borderRounding: (Tiling.desktopFrame ? (contentItem.Config.border.rounding * contentItem.Tokens.scale) : 0) * (1 - fsTransitionProg) * (1 - Hypr.stackingProgress)
    readonly property real shadowOpacity: Effects.shadowOpacity * (1 - fsTransitionProg)
    readonly property real borderLayoutThickness: hasFullscreen ? 0 : borderThickness
    readonly property real tileFrameRadius: !Hypr.stacking && !Tiling.gaps && Tiling.desktopFrame && !hasFullscreen
        ? (contentItem.Config.border.rounding * contentItem.Tokens.scale) : 0

    function syncTileFrame(): void {
        if (Hypr.usingLua && screen)
            Hypr.extras.message(`eval if hl.plugin.hyprbars and hl.plugin.hyprbars.tile_frame then hl.plugin.hyprbars.tile_frame(${JSON.stringify(screen.name)},${tileFrameRadius}) end`);
    }
    onTileFrameRadiusChanged: syncTileFrame()
    onScreenChanged: syncTileFrame()
    Component.onCompleted: syncTileFrame()

    Connections {
        target: Hypr
        function onConfigReloaded(): void { Qt.callLater(root.syncTileFrame); }
        function onUsingLuaChanged(): void { root.syncTileFrame(); }
    }

    property color surfaceColour: Colours.tPalette.m3surface

    readonly property int dragMaskPadding: {
        if (Hypr.stacking || !Tiling.desktopFrame)
            return 0;
        if (focusGrab.active || panels.popouts.isDetached)
            return 0;

        if (monitor?.lastIpcObject.specialWorkspace?.name || monitor?.activeWorkspace?.toplevels.values.length > 0)
            return 0;

        const thresholds = [];
        for (const panel of ["dashboard", "launcher", "session", "sidebar"])
            if (contentItem.Config[panel].enabled)
                thresholds.push(contentItem.Config[panel].dragThreshold);
        return Math.max(...thresholds);
    }

    SurfaceManager {
        id: surfaces
        drawers: root.screenState
        dock: panels.dock
        popup: panels.popouts
        contextMenu: bar.settingsMenu
        titleMenu: titlebarMenu
    }
    onHasFullscreenChanged: if (hasFullscreen) surfaces.closeAll()
    onBackingWindowVisibleChanged: if (!backingWindowVisible) surfaces.closeAll()

    name: "drawers"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    readonly property bool inOverview: Overview.active && Overview.monitorName === targetScreen?.name
    WlrLayershell.layer: inOverview || screenState.session || GameMode.enabled || (fsTransitionProg > 0 && contentItem.Config.general.showOverFullscreen) || (hasSpecialWorkspace && hasFullscreenOnNormalWs) ? WlrLayer.Overlay : WlrLayer.Top
    // The standalone launcher needs keyboard focus as soon as it opens.
    // A compositor grab would compete with the exclusive layer on first map.
    readonly property bool launcherFocus: panels.launcher.shouldBeActive || (inOverview && screenState.launcher)
    WlrLayershell.keyboardFocus: launcherFocus ? WlrKeyboardFocus.Exclusive : titlebarMenu.visible || screenState.sidebar || screenState.dashboard || screenState.launcher || screenState.session || screenState.clipboard || panels.dock.listOpen || panels.dock.menuOpen
        ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Open popups receive the dismissing click even over client
    // windows. The normal shaped input region resumes as soon as it closes.
    mask: launcherFocus || titlebarMenu.visible || screenState.session || screenState.clipboard || panels.dock.menuOpen || panels.dock.listOpen ? null
        : hasFullscreen && !inOverview && !((contentItem.Config.general.showOverFullscreen || GameMode.quietOn(targetScreen)) && focusGrab.active)
            ? emptyRegion : regions

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    WindowMenu { id:titlebarMenu; parent:root.contentItem;anchors.fill:parent;screen:root.screen;z:11000 }
    FocusScope {
        parent:root.contentItem;anchors.fill:parent;z:10001
        visible:root.screenState.session
        focus:visible
        Keys.onEscapePressed:root.screenState.session=false
        MouseArea {
            anchors.fill:parent
            onPressed:event=>{
                const p=panels.session.mapFromItem(parent,event.x,event.y);
                if(p.x<0||p.y<0||p.x>panels.session.width||p.y>panels.session.height)root.screenState.session=false;
                else event.accepted=false;
            }
        }
    }

    Behavior on fsTransitionProg {
        Anim {}
    }

    Behavior on surfaceColour {
        CAnim {}
    }

    Region {
        id: emptyRegion

        x: panels.x + panels.notifications.x
        y: panels.y + panels.notifications.y
        width: panels.notifications.width
        height: panels.notifications.height

        Region {
            x: root.width - width
            y: panels.y + panels.osdWrapper.y
            width: panels.osdWrapper.width * (1 - panels.osd.offsetScale) + root.borderThickness
            height: panels.osd.height
        }
    }

    Regions {
        id: regions

        bar: bar
        panels: panels
        win: root
    }

    TapHandler {
        parent: root.contentItem
        acceptedButtons: Qt.AllButtons
        onPressedChanged: if (pressed) {
            if (panels.launcher.shouldBeActive) {
                const p=panels.launcher.mapFromItem(root.contentItem,point.position.x,point.position.y);
                if (!panels.launcher.contains(p)) root.screenState.launcher=false;
            }
            panels.dock.dismissOutside(root.contentItem, point.position.x, point.position.y);
            panels.clipboard.dismissOutside(root.contentItem, point.position.x, point.position.y);
        }
    }

    // Observe presses before child MouseAreas (search, entries, panel buttons).
    // Reject the press afterwards so controls inside the drawer still work.
    MouseArea {
        parent: root.contentItem
        anchors.fill: parent
        z: 10000
        enabled: root.screenState.clipboard
        acceptedButtons: Qt.AllButtons
        onPressed: event => {
            event.accepted = false;
            panels.clipboard.dismissOutside(root.contentItem, event.x, event.y);
        }
    }

    HyprlandFocusGrab {
        id: focusGrab

        active: {
            // Overview already owns input. A second compositor grab can be
            // cleared as soon as the drawer receives its keyboard focus.
            if (root.launcherFocus || (root.inOverview && (panels.dock.listOpen || panels.dock.menuOpen))) return false;
            if (!root.backingWindowVisible) return false;
            if (titlebarMenu.visible || panels.dock.listOpen || panels.dock.menuOpen) return true;
            const s = root.screenState;
            const conf = root.contentItem.Config;
            if ((s.launcher && conf.launcher.enabled) || (s.session && conf.session.enabled) || (s.sidebar && conf.sidebar.enabled) || s.clipboard)
                return true;
            if ((Hypr.stacking || !conf.dashboard.showOnHover) && s.dashboard && conf.dashboard.enabled)
                return true;
            if (panels.popouts.currentName.startsWith("traymenu") && (panels.popouts.current as StackView)?.depth > 1)
                return true;
            return false;
        }
        windows: [root]
        onCleared: {
            if (surfaces.owner!=="context" && !panels.popouts.isDetached)
                surfaces.closeAll();
            bar.closeTray();
        }
    }

    StyledRect {
        anchors.fill: parent
        opacity: (root.screenState.session && Config.session.enabled) || panels.popouts.detachedMode !== "" ? 0.5 : 0
        color: Colours.palette.m3scrim

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    Item {
        anchors.fill: parent
        opacity: root.surfaceColour.a

        BlobGroup {
            id: blobGroup

            color: root.surfaceColour
            smoothing: (root.contentItem.Config.border.smoothing * root.contentItem.Tokens.scale)
            shadowColor: Effects.uiShadowsEnabled
                ? Qt.alpha(Colours.palette.m3shadow, Math.max(0, root.shadowOpacity)) : "transparent"
            shadowSize: Effects.uiShadowsEnabled ? Effects.effectiveShadowSize * root.contentItem.Tokens.scale : 0
            shadowOffset: 2 * root.contentItem.Tokens.scale
        }

        BlobInvertedRect {
            anchors.fill: parent
            anchors.margins: -50 // Make border thicker to smooth out bulge from closed drawers
            group: blobGroup
            radius: root.borderRounding
            borderLeft: root.borderThickness - anchors.margins - root.sdfBorderOffset
            borderRight: root.borderThickness - anchors.margins - root.sdfBorderOffset
            borderTop: (bar.content.surface==="full" ? bar.topInset : root.borderThickness) - anchors.margins - root.sdfBorderOffset
            borderBottom: bar.bottomInset - anchors.margins - root.sdfBorderOffset
        }

        BlobRect {
            deformScale: 0
            readonly property var dock: panels.dock
            readonly property bool joined: dock.unifiedSurface
            visible: dock.visible
            group: visible ? blobGroup : null
            x: panels.x + dock.x
            y: panels.y + dock.y + (joined && dock.atBottom ? dock.openSurface.y : 0)
            implicitWidth: dock.width
            implicitHeight: dock.height + (joined ? dock.openSurface.height : 0)
            radius: Tokens.rounding.extraLarge
        }

        Repeater {
            model: 7
            BlobRect {
                required property int index
                readonly property var dock: panels.dock
                readonly property var lobe: dock.membraneShapes[index] ?? null
                visible: dock.visible && lobe !== null
                group: visible ? blobGroup : null
                deformScale: 0
                x: panels.x+dock.x+(lobe?.x ?? 0)
                y: panels.y+dock.y+(lobe?.y ?? 0)
                implicitWidth: lobe?.w ?? 0
                implicitHeight: lobe?.h ?? 0
                radius: Math.min(width/2,height/2,Tokens.rounding.large+6*Tokens.scale)
            }
        }
        BlobRect {
            readonly property var dock:panels.dock
            readonly property real bumpRadius:dock.iconSize/2*(1+dock.absorptionAmount*0.22)
            visible:dock.visible && dock.absorptionAmount>0.001 && !GlobalConfig.appearance.reducedMotion
            group:visible ? blobGroup : null
            deformScale:0
            x:panels.x+dock.x+dock.absorptionCenter.x-bumpRadius
            y:panels.y+dock.y+dock.absorptionCenter.y-bumpRadius
            implicitWidth:bumpRadius*2;implicitHeight:implicitWidth;radius:bumpRadius
        }

        DockPopupBg { surface: panels.dock.listSurface }
        DockPopupBg { surface: panels.dock.menuSurface }
        BlobRect {
            readonly property var surface: panels.dock.previewSurface
            visible: surface.visible
            group: visible ? blobGroup : null
            x: panels.x + panels.dock.x + surface.x + surface.revealX
            y: panels.y + panels.dock.y + surface.y
            implicitWidth: surface.revealWidth
            implicitHeight: surface.height
            radius: Tokens.rounding.extraLarge
            deformScale: 0
        }

        PanelBg {
            id: dashBg
            objectName: "dashboardBackground"

            panel: panels.dashboard
            deformAmount: 0.1
        }

        PanelBg {
            id: clipboardBg
            objectName: "clipboardBackground"

            panel: panels.clipboard
            deformAmount: 0.1
        }

        PanelBg {
            id: launcherBg

            panel: panels.launcher
            deformAmount: 0.1
        }

        PanelBg {
            id: sessionBg

            panel: panels.sessionWrapper
            deformAmount: 0.2
            x: panels.x + panels.sessionWrapper.x + panels.session.x
            implicitWidth: panels.session.width
        }

        PanelBg {
            id: sidebarBg

            panel: panels.sidebar
            deformAmount: 0.03
            implicitHeight: panel.height * (1 / rawDeformMatrix.m22) + 2
            exclude: panels.sidebar.offsetScale > 0.08 ? [] : [utilsBg]
            bottomLeftRadius: Math.max(0, Math.min(1, panels.sidebar.offsetScale / 0.3)) * radius
        }

        PanelBg {
            id: osdBg

            panel: panels.osdWrapper
            deformAmount: 0.25
            x: panels.x + panels.osdWrapper.x + panels.osd.x
            implicitWidth: panels.osd.width
        }

        PanelBg {
            id: notifsBg

            panel: panels.notifications
        }

        PanelBg {
            id: utilsBg

            panel: panels.utilities
            deformAmount: panels.sidebar.visible ? 0.1 : 0.15
            exclude: panels.sidebar.offsetScale > 0.08 ? [] : [sidebarBg]
            topLeftRadius: Math.max(0, Math.min(1, panels.sidebar.offsetScale / 0.3)) * radius
        }

        PanelBg {
            id: popoutBg
            objectName: "popoutBackground"

            // Keep the animated popout background joined to the horizontal bar.
            property real extraDepth: panels.popouts.isDetached ? 0 : 0.2

            panel: panels.popoutsWrapper
            deformAmount: panels.popouts.isDetached ? 0.05 : panels.popouts.hasCurrent ? 0.15 : 0.1
            x: panels.x + panels.popoutsWrapper.x + panels.popouts.x
            y: panels.y + panels.popoutsWrapper.y + panels.popouts.y - (bar.atBottom ? 0 : panels.popouts.height * extraDepth)
            implicitWidth: panels.popouts.width
            implicitHeight: panels.popouts.height * (1 + extraDepth)

            Behavior on extraDepth {
                Anim {}
            }
        }
    }

    TilingEdgeHint {
        screen: root.screen
        win: root
        panels: panels
        bar: bar
        group: blobGroup
    }

    Interactions {
        id: interactions

        screen: root.screen
        popouts: panels.popouts
        screenState: root.screenState
        panels: panels
        bar: bar
        borderThickness: root.borderLayoutThickness
        fullscreen: root.hasFullscreen

        Panels {
            id: panels

            screen: root.screen
            screenState: root.screenState
            bar: bar
            borderThickness: root.borderThickness

            utilities.horizontalStretch: (sidebarBg.rawDeformMatrix.m11 - 1) / 2 + 1
            utilities.deformMatrix: utilsBg.rawDeformMatrix

            dashboard.transform: Matrix4x4 {
                matrix: dashBg.deformMatrix
            }
            clipboard.transform: Matrix4x4 {
                matrix: clipboardBg.deformMatrix
            }
            launcher.transform: Matrix4x4 {
                matrix: launcherBg.deformMatrix
            }
            session.transform: Matrix4x4 {
                matrix: sessionBg.deformMatrix
            }
            sidebar.transform: Matrix4x4 {
                matrix: sidebarBg.deformMatrix
            }
            osd.transform: Matrix4x4 {
                matrix: osdBg.deformMatrix
            }
            notifications.transform: Matrix4x4 {
                matrix: notifsBg.deformMatrix
            }
            utilities.transform: Matrix4x4 {
                matrix: utilsBg.deformMatrix
            }
            popouts.transform: Matrix4x4 {
                matrix: popoutBg.deformMatrix
            }
        }

        BarWrapper {
            id: bar

            screen: root.screen
            screenState: root.screenState
            popouts: panels.popouts

            fullscreen: root.hasFullscreen
        }
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "rootWindow"
        component: root
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "interactionWrapper"
        component: interactions
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "bar"
        component: bar
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "panels"
        component: panels
    }

    component DockPopupBg: BlobRect {
        deformScale: 0
        required property Item surface
        visible: panels.dock.visible && !panels.dock.unifiedSurface && surface.visible && surface.width > 0 && surface.height > 0
        group: visible ? blobGroup : null
        readonly property real joinDepth: Math.min(Tokens.rounding.extraLarge, (panels.dock.vertical ? panels.dock.width : panels.dock.height) / 2)
        x: panels.x + panels.dock.x + surface.x - (DockConf.position === "left" ? joinDepth : 0)
        y: panels.y + panels.dock.y + surface.y - (DockConf.position === "top" ? joinDepth : 0)
        implicitWidth: surface.width + (panels.dock.vertical ? joinDepth : 0)
        implicitHeight: surface.height + (panels.dock.vertical ? 0 : joinDepth)
        radius: Tokens.rounding.extraLarge
    }

    component PanelBg: BlobRect {
        required property Item panel
        property real deformAmount: 0.15

        visible: panel.visible && panel.width > 0 && panel.height > 0
        group: visible ? blobGroup : null
        x: panels.x + panel.x
        y: panels.y + panel.y
        implicitWidth: panel.width
        implicitHeight: panel.height
        radius: Tokens.rounding.extraLarge
        deformScale: Hypr.stacking ? 0 : (deformAmount * Config.appearance.deformScale) / 10000
    }
}
