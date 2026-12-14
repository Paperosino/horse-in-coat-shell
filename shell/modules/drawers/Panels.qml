import QtQuick
import Quickshell
import Hyprstack.Config
import qs.components
import qs.services
import qs.modules.dock as Dock
import qs.modules.bar as Bar
import qs.modules.dashboard as Dashboard
import qs.modules.launcher as Launcher
import qs.modules.notifications as Notifications
import qs.modules.osd as Osd
import qs.modules.session as Session
import qs.modules.sidebar as Sidebar
import qs.modules.utilities as Utilities
import qs.modules.bar.popouts as BarPopouts
import qs.modules.utilities.toasts as Toasts
import qs.modules.clipboard as ClipboardDrawer

Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property Bar.BarWrapper bar
    required property real borderThickness

    readonly property alias dock: dock
    readonly property alias osd: osd
    readonly property alias osdWrapper: osdWrapperObject
    readonly property alias notifications: notificationsObject
    readonly property alias session: session
    readonly property alias sessionWrapper: sessionWrapperObject
    readonly property alias launcher: launcher
    readonly property alias dashboard: dashboard
    readonly property alias clipboard: clipboard
    readonly property alias popouts: popoutsWrapperObject.content
    readonly property alias popoutsWrapper: popoutsWrapperObject
    readonly property alias utilities: utilities
    readonly property alias toasts: toasts
    readonly property alias sidebar: sidebarObject
    readonly property bool notificationPopoutOverlap: popoutsWrapperObject.visible && !popouts.isDetached
        && popoutsWrapperObject.x < width && popoutsWrapperObject.x + popoutsWrapperObject.width > width - notificationsObject.width
    readonly property real notificationPopupOffset: !bar.atBottom && notificationPopoutOverlap
        ? Math.max(0, popoutsWrapperObject.y + popoutsWrapperObject.height) : 0
    readonly property real sidebarTop: bar.atBottom ? 0
        : Math.max(0, notificationsObject.y + notificationsObject.height + 5)
    readonly property rect osdPlacement: {
        const w = osdWrapperObject.width, h = osdWrapperObject.height;
        const x = width - w - sessionWrapperObject.width;
        const y = Math.max(0, (height-h)/2);
        const popup = popoutsWrapperObject;
        // Keep the gap within the shared circular SDF blend radius.
        const gap = Math.min(8, Config.border.smoothing * 0.35) * Tokens.scale;
        if (!popup.visible || popouts.isDetached || popup.x+popup.width <= x || popup.x >= x+w
            || popup.y+popup.height+gap <= y || popup.y-gap >= y+h) return Qt.rect(0,y,w,h);
        const below = popup.y+popup.height+gap, above = popup.y-h-gap;
        if (!bar.atBottom && below+h <= height) return Qt.rect(0,below,w,h);
        if (above >= 0) return Qt.rect(0,above,w,h);
        if (below+h <= height) return Qt.rect(0,below,w,h);
        return Qt.rect(Math.max(0,x-popup.x+w+gap),y,w,h);
    }

    anchors.fill: parent
    anchors.margins: borderThickness
    anchors.topMargin: bar.topInset + ExtraPanels.inset(screen.name,"top")
    anchors.bottomMargin: bar.bottomInset + ExtraPanels.inset(screen.name,"bottom")

    Item {
        id: osdWrapperObject

        y: root.osdPlacement.y
        anchors.right: parent.right
        anchors.rightMargin: sessionWrapperObject.anchors.rightMargin + session.width * (1 - session.offsetScale) + root.osdPlacement.x
        clip: sidebarObject.visible || session.visible

        implicitWidth: osd.implicitWidth * (1 - osd.offsetScale)
        implicitHeight: osd.implicitHeight

        Osd.Wrapper {
            id: osd

            screen: root.screen
            screenState: root.screenState
            sidebarOrSessionVisible: sidebarObject.visible || session.visible

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Notifications.Wrapper {
        id: notificationsObject

        screenState: root.screenState
        sidebarPanel: sidebarObject
        osdPanel: osdWrapperObject
        sessionPanel: sessionWrapperObject
        utilitiesPanel: utilities
        originY: y
        availableHeight: Math.max(0, root.height - Math.max(0, y)
            - (root.bar.atBottom && root.notificationPopoutOverlap ? popoutsWrapperObject.height : 0))

        anchors.top: parent.top
        anchors.topMargin: root.notificationPopupOffset - 5
        anchors.right: parent.right
    }

    Item {
        id: sessionWrapperObject
        z: root.screenState.controlCenter ? 2 : 0

        readonly property string position:root.screenState.controlCenter ? ControlLayout.position : "right"
        readonly property real gap:root.screenState.controlCenter ? Math.min(ControlLayout.gap*Tokens.scale,root.width/5,root.height/5) : 0
        // Reserve only the visible dock edge, in the same logical coordinates as the sheet.
        readonly property real dockInset: dock.visible && (root.screenState.controlCenter || !dock.vertical)
            ? (dock.vertical ? dock.width : dock.height) * (1 - dock.hiddenFraction) : 0
        readonly property real availableWidth: root.width - (dock.vertical ? dockInset : 0)
        readonly property real availableHeight: root.height - (dock.vertical ? 0 : dockInset)
        readonly property real edgeGap: {
            if (position === "center" || position === "top-center" || sidebarObject.visible) return -1;
            if (dockInset > 0 && DockConf.position === (position === "top-left" ? "left" : "right")) return -1;
            return gap + root.borderThickness;
        }
        readonly property real originX: DockConf.position === "left" ? dockInset : 0
        readonly property real originY: DockConf.position === "top" ? dockInset : 0
        x: originX + (position === "top-left" ? gap : position === "center" || position === "top-center"
            ? (availableWidth - width) / 2 : availableWidth - width - gap - anchors.rightMargin)
        y: originY + (position.startsWith("top-") ? gap : (availableHeight - height) / 2)
        anchors.rightMargin: sidebarObject.width * (1 - sidebarObject.offsetScale)
        clip: sidebarObject.visible

        implicitWidth: session.implicitWidth * (1 - session.offsetScale)
        implicitHeight: session.implicitHeight

        Session.Wrapper {
            id: session

            screenState: root.screenState
            sidebarVisible: sidebarObject.visible

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    readonly property alias dockEdge: dockEdge
    Item {
        id: dockEdge
        visible: DockConf.enabled && DockConf.autoHide && !root.bar.fullscreen && !root.bar.disabled
        readonly property real depth: Math.max(3,4*Tokens.scale)
        width: dock.vertical ? depth : dock.width
        height: dock.vertical ? dock.height : depth
        x: dock.vertical ? (DockConf.position==="left" ? -root.x : root.parent.width-root.x-width) : dock.baseX
        y: dock.vertical ? dock.baseY : (dock.atBottom ? root.height-height : 0)
        HoverHandler { id: edgeHover }
    }
    Timer {
        id: hideDelay
        interval: 360
        onTriggered: if (!dock.keepOpen) dock.revealed = false
    }
    Dock.DockContent {
        id: dock
        screen: root.screen
        screenState: root.screenState
        readonly property bool keepOpen: edgeHover.hovered || engaged || screenState.launcher || screenState.dashboard
        property bool revealed: false
        onKeepOpenChanged: {
            if (keepOpen) { hideDelay.stop(); revealed = true; }
            else hideDelay.restart();
        }
        readonly property bool inOverview: Overview.active && Overview.monitorName === screen.name
        property real hiddenFraction: DockConf.autoHide && !inOverview && !keepOpen && !revealed ? 1 : 0
        Behavior on hiddenFraction {
            enabled: DockConf.animations && !GlobalConfig.appearance.reducedMotion
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
        panelVisible: inOverview || (!root.bar.fullscreen && !root.bar.disabled && (hiddenFraction < 1 || screenState.launcher))
        readonly property real dashboardDepth: dashboard.visible ? Math.max(0, Math.min(dashboard.height, dashboard.atBottom ? root.height - dashboard.y : dashboard.y + dashboard.height)) : 0
        readonly property real rightDepth: Math.max(sidebarObject.visible ? sidebarObject.width * (1 - sidebarObject.offsetScale) : 0,
            session.visible && !root.screenState.controlCenter ? sessionWrapperObject.width : 0, osd.visible ? osdWrapperObject.width : 0)
        readonly property real bottomLift: DockConf.position === "bottom" && dashboard.atBottom ? dashboardDepth : 0
        readonly property real topLift: DockConf.position === "top" && !dashboard.atBottom ? dashboardDepth : 0
        property real horizontalAnchor: DockConf.position === "left" ? 0 : DockConf.position === "right" ? 1 : 0.5
        property real verticalAnchor: DockConf.position === "top" ? 0 : DockConf.position === "bottom" ? 1 : 0.5
        Behavior on horizontalAnchor { Anim {} }
        Behavior on verticalAnchor { Anim {} }
        readonly property real baseX: (root.width - width) * horizontalAnchor
        readonly property real baseY: (root.height - height) * verticalAnchor
        maxWidth: root.width
        viewportHeight: root.height
        maxHeight: Math.max(0, root.height - bottomLift - topLift)
        x: baseX - (DockConf.position === "right" ? rightDepth : 0) + (vertical ? (horizontalAnchor*2-1)*(width+root.borderThickness)*hiddenFraction : 0)
        y: baseY - bottomLift + topLift + (vertical ? 0 : (verticalAnchor*2-1)*(height+(atBottom ? root.anchors.bottomMargin : root.anchors.topMargin))*hiddenFraction)
    }

    Launcher.Wrapper {
        id: launcher

        screen: root.screen
        screenState: root.screenState
        panels: root

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
    }

    Dashboard.Wrapper {
        id: dashboard

        screenState: root.screenState
        readonly property var manager: (root.QsWindow.window as ContentWindow)?.surfaceManager
        readonly property point origin: manager?.dashboardAnchor ?? Qt.point(-1,-1)
        atBottom: origin.y<0 ? !root.bar.atBottom : origin.y>root.height/2
        x: origin.x<0 ? (root.width-width)/2 : Math.max(0,Math.min(root.width-width,origin.x-root.x-width/2))
        onVisibleChanged: if (!visible && manager && !root.screenState.dashboard)
            manager.dashboardAnchor=Qt.point(-1,-1)
    }

    ClipboardDrawer.Wrapper {
        id: clipboard

        screenState: root.screenState
        atBottom: root.bar.atBottom

        anchors.horizontalCenter: parent.horizontalCenter
    }

    BarPopouts.ClipWrapper {
        id: popoutsWrapperObject

        screen: root.screen
        borderThickness: root.borderThickness
        atBottom: root.bar.atBottom
    }

    Utilities.Wrapper {
        id: utilities

        screenState: root.screenState
        sidebar: sidebarObject
        popouts: popoutsWrapperObject.content
        atBottom: screenState.sidebar || sidebarObject.visible || !root.bar.atBottom

        y: atBottom ? parent.height - height
            + (root.bar.atBottom && sidebarObject.visible ? sidebarObject.slideDistance : height + 5) * offsetScale
            : -(height + 5) * offsetScale
        anchors.right: parent.right
    }

    Toasts.Toasts {
        id: toasts

        anchors.bottom: sidebarObject.visible || !utilities.atBottom ? parent.bottom : utilities.top
        anchors.right: root.screenState.controlCenter && session.visible && sessionWrapperObject.x>=width+Tokens.padding.medium
            ? sessionWrapperObject.left : sidebarObject.left
        anchors.margins: Tokens.padding.medium
    }

    Sidebar.Wrapper {
        id: sidebarObject
        readonly property real bottomClearance: !dock.vertical && dock.atBottom && Config.session.enabled
            ? sessionWrapperObject.dockInset : 0
        readonly property real topClearance: !dock.vertical && !dock.atBottom && Config.session.enabled
            ? sessionWrapperObject.dockInset : 0

        screenState: root.screenState
        atBottom: root.bar.atBottom
        slideDistance: root.height - root.sidebarTop + 5
        readyToOpen: sidebarObject.contentPrepared && (Config.session.enabled || !Config.utilities.enabled || utilities.contentPrepared)

        anchors.top: notificationsObject.bottom
        anchors.bottom: utilities.atBottom ? utilities.top : parent.bottom
        anchors.right: parent.right
        anchors.topMargin: 5 + topClearance
        anchors.bottomMargin: bottomClearance

        states: State {
            name: "bottom"
            when: sidebarObject.atBottom

            AnchorChanges {
                target: sidebarObject
                anchors.top: undefined
                anchors.bottom: undefined
            }

            PropertyChanges {
                sidebarObject.y: root.sidebarTop + sidebarObject.topClearance + sidebarObject.slideDistance * sidebarObject.offsetScale
                sidebarObject.height: Math.max(0, root.height - root.sidebarTop - utilities.height - sidebarObject.topClearance - sidebarObject.bottomClearance)
            }
        }
    }
}
