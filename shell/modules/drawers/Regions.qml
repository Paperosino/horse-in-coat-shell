pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Hyprstack.Config
import qs.modules.bar as Bar

Region {
    id: root

    required property Bar.BarWrapper bar
    required property Panels panels
    required property var win

    readonly property real borderThickness: win.borderThickness
    readonly property real clampedThickness: bar.atBottom ? 0 : Math.max(2, (win.contentItem.Config.border.minThickness * win.contentItem.Tokens.scale), win.borderThickness)

    readonly property real topDepth: Math.max(clampedThickness, bar.topInset, bar.atBottom ? 0 : bar.revealDepth)
    readonly property real bottomDepth: Math.max(clampedThickness, bar.bottomInset, bar.atBottom ? bar.revealDepth : 0)

    x: clampedThickness + win.dragMaskPadding
    y: topDepth + win.dragMaskPadding
    width: win.width - clampedThickness * 2 - win.dragMaskPadding * 2
    height: win.height - topDepth - bottomDepth - win.dragMaskPadding * 2
    intersection: Intersection.Xor

    Region {
        // A small, deliberate quick-settings corner. The rest of the top edge
        // belongs to the maximized application, including its tab hitboxes.
        x: root.win.width - width
        y: root.bar.atBottom ? 0 : root.win.height - height
        width: root.win.contentItem.Config.utilities.enabled ? 8 : 0
        height: width
        intersection: Intersection.Subtract
    }

    R {
        panel: root.panels.dashboard
        x: root.panels.x + panel.x + (panel.width - root.panels.dashboard.interactionWidth) / 2
        width: root.panels.dashboard.interactionWidth
        y: root.panels.dashboard.atBottom ? root.win.height - height : 0
        height: root.panels.dashboard.interactionHeight * Math.max(0, 1 - root.panels.dashboard.offsetScale)
            + (root.panels.dashboard.atBottom ? root.bar.bottomInset : root.bar.topInset)
    }

    R {
        panel: root.panels.clipboard
        x: root.panels.x + panel.x
        width: panel.width
        y: root.panels.clipboard.atBottom ? root.win.height - height : 0
        height: panel.height * (1 - root.panels.clipboard.offsetScale)
            + (root.panels.clipboard.atBottom ? root.bar.bottomInset : root.bar.topInset)
    }

    Region {
        readonly property var edge: root.panels.dockEdge
        x: root.panels.x + edge.x
        y: root.panels.y + edge.y
        width: edge.visible ? edge.width : 0
        height: edge.visible ? edge.height : 0
        intersection: Intersection.Subtract
    }

    R {
        panel: root.panels.dock
        width: panel.visible ? panel.width : 0
    }

    Region {
        readonly property var dock:root.panels.dock
        readonly property rect bounds:dock.inputBounds
        x:root.panels.x+dock.x+bounds.x
        y:root.panels.y+dock.y+bounds.y
        width:dock.visible ? bounds.width : 0
        height:dock.visible ? bounds.height : 0
        intersection:Intersection.Subtract
    }

    Region {
        readonly property var surface: root.panels.dock.listSurface
        x: root.panels.x + root.panels.dock.x + surface.x
        y: root.panels.y + root.panels.dock.y + surface.y
        width: root.panels.dock.visible ? surface.width : 0
        height: surface.height
        intersection: Intersection.Subtract
    }

    Region {
        readonly property var surface: root.panels.dock.menuSurface
        x: root.panels.x + root.panels.dock.x + surface.x
        y: root.panels.y + root.panels.dock.y + surface.y
        width: root.panels.dock.visible ? surface.width : 0
        height: surface.height
        intersection: Intersection.Subtract
    }

    Region {
        readonly property var surface: root.panels.dock.previewSurface
        x: root.panels.x + root.panels.dock.x + surface.x + surface.revealX
        y: root.panels.y + root.panels.dock.y + surface.y
        width: surface.visible ? surface.revealWidth : 0
        height: surface.visible ? surface.height : 0
        intersection: Intersection.Subtract
    }

    R {
        panel: root.panels.launcher
        y: root.win.height - height
        height: panel.height * (1 - root.panels.launcher.offsetScale) + root.bar.bottomInset
    }

    R {
        id: sessionRegion

        panel: root.panels.sessionWrapper
        x: root.win.width - width
        width: panel.width * (1 - root.panels.session.offsetScale) + root.borderThickness + sidebarRegion.width
    }

    R {
        id: sidebarRegion

        panel: root.panels.sidebar
        x: root.bar.atBottom ? root.panels.x + panel.x : root.win.width - width
        width: root.bar.atBottom ? (panel.visible ? panel.width + root.borderThickness : 0)
            : panel.width * (1 - root.panels.sidebar.offsetScale) + root.borderThickness
        height: root.bar.atBottom ? Math.max(0, Math.min(panel.height, root.win.height - root.bar.bottomInset - y)) : panel.height
    }

    R {
        panel: root.panels.osdWrapper
        x: root.win.width - width
        // Stacking has no frame. Keep the closed OSD's edge reachable while
        // leaving the top hot corner and bottom taskbar to their own menus.
        y: Math.max(8, root.panels.y + panel.y)
        height: Math.max(0, Math.min(panel.height, root.win.height - root.bar.bottomInset - y))
        width: Math.max(root.bar.atBottom && root.win.contentItem.Config.osd.enabled ? 3 : 0,
            root.panels.osd.hovered && root.panels.osd.shouldBeActive
                ? panel.width + root.borderThickness + sessionRegion.width : 0)
    }

    Region {
        id: toastCutout
        intersection: Intersection.Subtract
        Component.onCompleted: toastCutout.regions.push(root.panels.toasts.issueInput)
    }

    R {
        panel: root.panels.notifications
        y: 0
        height: panel.height + root.bar.topInset
    }

    R {
        panel: root.panels.utilities
        y: root.panels.utilities.atBottom ? root.win.height - height : 0
        height: panel.height * (1 - root.panels.utilities.offsetScale)
            + (root.panels.utilities.atBottom ? root.bar.bottomInset : root.bar.topInset)
    }

    R {
        panel: root.panels.popoutsWrapper
        readonly property var popup: root.panels.popoutsWrapper
        width: popup.heldOpen ? popup.heldWidth : 0
        height: popup.heldOpen ? popup.heldHeight : 0
        x: root.panels.x + popup.heldX
        y: root.panels.y + (popup.detached ? (root.panels.height-height)/2 :
            popup.atBottom ? root.panels.height-height : 0)
    }

    component R: Region {
        required property Item panel

        x: root.panels.x + panel.x
        y: root.panels.y + panel.y
        width: panel.width
        height: panel.height
        intersection: Intersection.Subtract
    }
}
