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

    readonly property alias bar: barObject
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
        if (focusGrab.active || panelsObject.popouts.isDetached)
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
        dock: panelsObject.dock
        popup: panelsObject.popouts
        contextMenu: barObject.settingsMenu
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
    readonly property bool launcherFocus: panelsObject.launcher.shouldBeActive || (inOverview && screenState.launcher)
    // Only an explicitly opened menu or confirmation acquires keyboard input.
    // A client finishing startup can take OnDemand focus during menu navigation.
    // Use the popup layer alone until dismissal, leaving overview input untouched.
    readonly property bool dockMenuFocus: panelsObject.dock.menuOpen && !inOverview
    readonly property bool popupFocus: interactions.menuVisible || interactions.utilityDialog || dockMenuFocus
    WlrLayershell.keyboardFocus: launcherFocus || popupFocus ? WlrKeyboardFocus.Exclusive : titlebarMenu.visible || screenState.sidebar || screenState.dashboard || screenState.launcher || screenState.session || screenState.clipboard || panelsObject.dock.listOpen || panelsObject.dock.menuOpen
        ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Open popups receive the dismissing click even over client
    // windows. The normal shaped input region resumes as soon as it closes.
    mask: launcherFocus || popupFocus || titlebarMenu.visible || screenState.session || screenState.clipboard || panelsObject.dock.menuOpen || panelsObject.dock.listOpen ? null
        : hasFullscreen && !inOverview && !((contentItem.Config.general.showOverFullscreen || GameMode.quietOn(targetScreen)) && focusGrab.active)
            ? emptyRegion : regions

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    MouseArea {
        parent: root.contentItem
        anchors.fill: parent
        z: 10002
        visible: interactions.utilityDialog
        acceptedButtons: Qt.AllButtons
        onPressed: event => {
            const panel = panelsObject.utilities;
            const point = panel.mapFromItem(parent, event.x, event.y);
            if (panel.contains(point)) event.accepted = false;
            else panel.pendingDeletion = "";
        }
    }

    WindowMenu { id:titlebarMenu; parent:root.contentItem;anchors.fill:parent;screen:root.screen;z:11000 }
    FocusScope {
        parent:root.contentItem;anchors.fill:parent;z:10001
        visible:root.screenState.session
        focus:visible
        Keys.onEscapePressed:panelsObject.session.dismiss()
        MouseArea {
            anchors.fill:parent
            onPressed:event=>{
                const p=panelsObject.session.mapFromItem(parent,event.x,event.y);
                if(p.x<0||p.y<0||p.x>panelsObject.session.width||p.y>panelsObject.session.height)root.screenState.session=false;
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
        Component.onCompleted: emptyRegion.regions.push(panelsObject.toasts.issueInput)

        x: panelsObject.x + panelsObject.notifications.x
        y: panelsObject.y + panelsObject.notifications.y
        width: panelsObject.notifications.width
        height: panelsObject.notifications.height

        Region {
            x: root.width - width
            y: panelsObject.y + panelsObject.osdWrapper.y
            width: panelsObject.osdWrapper.width * (1 - panelsObject.osd.offsetScale) + root.borderThickness
            height: panelsObject.osd.height
        }
    }

    Regions {
        id: regions

        bar: barObject
        panels: panelsObject
        win: root
    }

    TapHandler {
        parent: root.contentItem
        acceptedButtons: Qt.AllButtons
        onPressedChanged: if (pressed) {
            if (panelsObject.launcher.shouldBeActive) {
                const p=panelsObject.launcher.mapFromItem(root.contentItem,point.position.x,point.position.y);
                if (!panelsObject.launcher.contains(p)) root.screenState.launcher=false;
            }
            panelsObject.dock.dismissOutside(root.contentItem, point.position.x, point.position.y);
            panelsObject.clipboard.dismissOutside(root.contentItem, point.position.x, point.position.y);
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
            panelsObject.clipboard.dismissOutside(root.contentItem, event.x, event.y);
        }
    }

    HyprlandFocusGrab {
        id: focusGrab

        active: {
            // Overview already owns input. A second compositor grab can be
            // cleared as soon as the drawer receives its keyboard focus.
            if (root.launcherFocus || root.popupFocus || (root.inOverview && (panelsObject.dock.listOpen || panelsObject.dock.menuOpen))) return false;
            if (!root.backingWindowVisible) return false;
            if (titlebarMenu.visible || panelsObject.dock.listOpen || panelsObject.dock.menuOpen) return true;
            const s = root.screenState;
            const conf = root.contentItem.Config;
            if ((s.launcher && conf.launcher.enabled) || (s.session && conf.session.enabled) || (s.sidebar && conf.sidebar.enabled) || s.clipboard)
                return true;
            if ((Hypr.stacking || !conf.dashboard.showOnHover) && s.dashboard && conf.dashboard.enabled)
                return true;
            if (panelsObject.popouts.currentName.startsWith("traymenu") && (panelsObject.popouts.current as StackView)?.depth > 1)
                return true;
            return false;
        }
        windows: [root]
        onCleared: {
            if (surfaces.owner!=="context" && !panelsObject.popouts.isDetached)
                surfaces.closeAll();
            barObject.closeTray();
        }
    }

    StyledRect {
        anchors.fill: parent
        opacity: (root.screenState.session && Config.session.enabled) || panelsObject.popouts.detachedMode !== "" ? 0.5 : 0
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
            borderTop: (barObject.content.surface==="full" ? barObject.topInset : root.borderThickness) - anchors.margins - root.sdfBorderOffset
            borderBottom: barObject.bottomInset - anchors.margins - root.sdfBorderOffset
        }

        BlobRect {
            deformScale: 0
            readonly property var dock: panelsObject.dock
            readonly property bool joined: dock.unifiedSurface
            visible: dock.visible
            group: visible ? blobGroup : null
            x: panelsObject.x + dock.x
            y: panelsObject.y + dock.y + (joined && dock.atBottom ? dock.openSurface.y : 0)
            implicitWidth: dock.width
            implicitHeight: dock.height + (joined ? dock.openSurface.height : 0)
            radius: Tokens.rounding.extraLarge
        }

        Repeater {
            model: 7
            BlobRect {
                required property int index
                readonly property var dock: panelsObject.dock
                readonly property var lobe: dock.membraneShapes[index] ?? null
                visible: dock.visible && lobe !== null
                group: visible ? blobGroup : null
                deformScale: 0
                x: panelsObject.x+dock.x+(lobe?.x ?? 0)
                y: panelsObject.y+dock.y+(lobe?.y ?? 0)
                implicitWidth: lobe?.w ?? 0
                implicitHeight: lobe?.h ?? 0
                radius: Math.min(width/2,height/2,Tokens.rounding.large+6*Tokens.scale)
            }
        }
        BlobRect {
            readonly property var dock:panelsObject.dock
            readonly property real bumpRadius:dock.iconSize/2*(1+dock.absorptionAmount*0.22)
            visible:dock.visible && dock.absorptionAmount>0.001 && !GlobalConfig.appearance.reducedMotion
            group:visible ? blobGroup : null
            deformScale:0
            x:panelsObject.x+dock.x+dock.absorptionCenter.x-bumpRadius
            y:panelsObject.y+dock.y+dock.absorptionCenter.y-bumpRadius
            implicitWidth:bumpRadius*2;implicitHeight:implicitWidth;radius:bumpRadius
        }

        DockPopupBg { surface: panelsObject.dock.listSurface }
        DockPopupBg { surface: panelsObject.dock.menuSurface }
        BlobRect {
            readonly property var surface: panelsObject.dock.previewSurface
            visible: surface.visible
            group: visible ? blobGroup : null
            x: panelsObject.x + panelsObject.dock.x + surface.x + surface.revealX
            y: panelsObject.y + panelsObject.dock.y + surface.y
            implicitWidth: surface.revealWidth
            implicitHeight: surface.height
            radius: Tokens.rounding.extraLarge
            deformScale: 0
        }

        PanelBg {
            id: dashBg
            objectName: "dashboardBackground"

            panel: panelsObject.dashboard
            deformAmount: 0.1
        }

        PanelBg {
            id: clipboardBg
            objectName: "clipboardBackground"

            panel: panelsObject.clipboard
            deformAmount: 0.1
        }

        PanelBg {
            id: launcherBg

            panel: panelsObject.launcher
            deformAmount: 0.1
        }

        PanelBg {
            id: sessionBg
            // The outlined quick panel owns its surface and local button blobs.
            visible: !root.screenState.controlCenter && panel.visible && panel.width > 0 && panel.height > 0

            panel: panelsObject.sessionWrapper
            deformAmount: 0.2
            x: panelsObject.x + panelsObject.sessionWrapper.x + panelsObject.session.x
            implicitWidth: panelsObject.session.width
        }

        PanelBg {
            id: sidebarBg

            panel: panelsObject.sidebar
            deformAmount: 0.03
            implicitHeight: panel.height * (1 / rawDeformMatrix.m22) + 2
            exclude: panelsObject.sidebar.offsetScale > 0.08 ? [] : [utilsBg]
            bottomLeftRadius: Math.max(0, Math.min(1, panelsObject.sidebar.offsetScale / 0.3)) * radius
        }

        PanelBg {
            id: osdBg

            panel: panelsObject.osdWrapper
            deformAmount: 0.25
            x: panelsObject.x + panelsObject.osdWrapper.x + panelsObject.osd.x
            implicitWidth: panelsObject.osd.width
        }

        PanelBg {
            id: notifsBg

            panel: panelsObject.notifications
        }

        PanelBg {
            id: utilsBg

            panel: panelsObject.utilities
            deformAmount: panelsObject.sidebar.visible ? 0.1 : 0.15
            exclude: panelsObject.sidebar.offsetScale > 0.08 ? [] : [sidebarBg]
            topLeftRadius: Math.max(0, Math.min(1, panelsObject.sidebar.offsetScale / 0.3)) * radius
        }

        PanelBg {
            id: popoutBg
            objectName: "popoutBackground"

            // Keep the animated popout background joined to the horizontal bar.
            property real extraDepth: panelsObject.popouts.isDetached ? 0 : 0.2

            panel: panelsObject.popoutsWrapper
            deformAmount: panelsObject.popouts.isDetached ? 0.05 : panelsObject.popouts.hasCurrent ? 0.15 : 0.1
            x: panelsObject.x + panelsObject.popoutsWrapper.x + panelsObject.popouts.x
            y: panelsObject.y + panelsObject.popoutsWrapper.y + panelsObject.popouts.y - (barObject.atBottom ? 0 : panelsObject.popouts.height * extraDepth)
            implicitWidth: panelsObject.popouts.width
            implicitHeight: panelsObject.popouts.height * (1 + extraDepth)

            Behavior on extraDepth {
                Anim {}
            }
        }
    }

    TilingEdgeHint {
        screen: root.screen
        win: root
        panels: panelsObject
        bar: barObject
        group: blobGroup
    }

    Interactions {
        id: interactions

        screen: root.screen
        popouts: panelsObject.popouts
        screenState: root.screenState
        panels: panelsObject
        bar: barObject
        borderThickness: root.borderLayoutThickness
        fullscreen: root.hasFullscreen

        Panels {
            id: panelsObject

            screen: root.screen
            screenState: root.screenState
            bar: barObject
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
                matrix: root.screenState.controlCenter ? Qt.matrix4x4() : sessionBg.deformMatrix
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
            id: barObject

            screen: root.screen
            screenState: root.screenState
            popouts: panelsObject.popouts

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
        component: barObject
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "panels"
        component: panelsObject
    }

    component DockPopupBg: BlobRect {
        deformScale: 0
        required property Item surface
        visible: panelsObject.dock.visible && !panelsObject.dock.unifiedSurface && surface.visible && surface.width > 0 && surface.height > 0
        group: visible ? blobGroup : null
        readonly property real joinDepth: Math.min(Tokens.rounding.extraLarge, (panelsObject.dock.vertical ? panelsObject.dock.width : panelsObject.dock.height) / 2)
        x: panelsObject.x + panelsObject.dock.x + surface.x - (DockConf.position === "left" ? joinDepth : 0)
        y: panelsObject.y + panelsObject.dock.y + surface.y - (DockConf.position === "top" ? joinDepth : 0)
        implicitWidth: surface.width + (panelsObject.dock.vertical ? joinDepth : 0)
        implicitHeight: surface.height + (panelsObject.dock.vertical ? 0 : joinDepth)
        radius: Tokens.rounding.extraLarge
    }

    component PanelBg: BlobRect {
        required property Item panel
        property real deformAmount: 0.15

        visible: panel.visible && panel.width > 0 && panel.height > 0
        group: visible ? blobGroup : null
        x: panelsObject.x + panel.x
        y: panelsObject.y + panel.y
        implicitWidth: panel.width
        implicitHeight: panel.height
        radius: Tokens.rounding.extraLarge
        deformScale: Hypr.stacking ? 0 : (deformAmount * Config.appearance.deformScale) / 10000
    }
}
