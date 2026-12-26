pragma ComponentBehavior: Bound

import qs.modules.extensions
import "popouts" as BarPopouts
import "components"
import "components/workspaces"
import QtQuick
import "../../utils/scripts/wheel.js" as WheelSteps
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import qs.components
import qs.components.controls
import Hyprstack.I18n
import qs.services
import "../../utils/scripts/panel-layout.js" as PanelLayout

Item {
    id: root

    property string surface: "full"
    readonly property bool compact: ["pill","notch","island-top-center"].includes(surface)
    readonly property real inset: compact ? Math.max(0, (width-Math.max(layout.implicitWidth,
        surface==="pill" ? width*0.76 : surface==="notch" ? width*0.58 : 0))/2) : 0
    property real iconRasterScale: 1
    required property ShellScreen screen
    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen
    readonly property int hPadding: Tokens.padding.large
    readonly property real spacing: Tokens.spacing.medium
    readonly property var rowEntries: layout.children.filter(c => c.entryId && c.visible)
    readonly property var entryItems: centeredTitle.visible ? [...rowEntries, centeredTitle] : rowEntries
    readonly property real titleWidth: {
        let left = hPadding, right = hPadding;
        const firstSpacer = rowEntries.findIndex(c => c.entryId === "spacer");
        let lastSpacer = -1;
        for (let i = rowEntries.length - 1; i >= 0; --i) {
            if (rowEntries[i].entryId === "spacer") {
                lastSpacer = i;
                break;
            }
        }
        for (let i = 0; i < rowEntries.length; ++i) {
            const item = rowEntries[i];
            if (item.entryId === "spacer" || item.entryId === "activeWindow") continue;
            if (firstSpacer >= 0 && i < firstSpacer)
                left += item.width + spacing;
            else if (lastSpacer >= 0 && i > lastSpacer)
                right += item.width + spacing;
            else if (firstSpacer < 0 && ["logo", "workspaces"].includes(item.entryId))
                left += item.width + spacing;
            else if (firstSpacer < 0)
                right += item.width + spacing;
        }
        return PanelLayout.centeredWidth(width, left, right, spacing);
    }
    function entryAt(x: real): var {
        for (const item of entryItems) {
            if (item.entryId === "spacer") continue;
            const position = item.mapToItem(root, 0, 0);
            if (x >= position.x && x < position.x + item.width)
                return item;
        }
        return null;
    }

    function contextIdAt(x: real): string {
        const entry = entryAt(x);
        if (entry?.entryId === "statusIcons") {
            const items = entry.item?.items;
            const icon = items?.childAt(mapToItem(items, x, height / 2).x, items.height / 2);
            return icon?.name ?? "statusIcons";
        }
        return entry?.entryId ?? "";
    }

    function closeTray(): void {
        if (!Config.bar.tray.compact)
            return;

        for (let i = 0; i < repeater.count; i++) {
            const tray = (repeater.itemAt(i) as EntryWrapper)?.item as Tray;
            if (tray)
                tray.expanded = false;
        }
    }

    function checkPopout(x: real): void {
        const ch = entryAt(x) as EntryWrapper;
        if (ch?.entryId === "tasks") {
            closeTray();
            return;
        }
        if (ch?.entryId !== "tray")
            closeTray();

        if (!ch) {
            popouts.hasCurrent = false;
            return;
        }

        const id = ch.entryId;
        if (id === "statusIcons" && Config.bar.popouts.statusIcons) {
            const items = (ch.item as StatusIcons).items;
            const icon = items.childAt(mapToItem(items, x, height / 2).x, items.height / 2);
            if (icon && "name" in icon && icon.name) {
                popouts.currentName = icon.name;
                popouts.currentCenter = Qt.binding(() => icon.mapToItem(root.parent, icon.width / 2, 0).x);
                popouts.hasCurrent = true;
            } else {
                popouts.hasCurrent = false;
            }
        } else if (id === "tray" && Config.bar.popouts.tray) {
            const tray = ch.item as Tray;
            if (!Config.bar.tray.compact || (tray.expanded && !tray.expandIcon.contains(mapToItem(tray.expandIcon, x, height / 2)))) {
                const trayItem = tray.layout.childAt(mapToItem(tray.layout, x, height / 2).x, tray.layout.height / 2) as TrayItem;
                if (trayItem?.modelData?.hasMenu) {
                    popouts.trayTarget = trayItem.modelData;
                    popouts.currentName = "traymenu";
                    popouts.currentCenter = Qt.binding(() => trayItem.mapToItem(root.parent, trayItem.width / 2, 0).x);
                    popouts.hasCurrent = true;
                } else {
                    popouts.hasCurrent = false;
                }
            } else {
                popouts.hasCurrent = false;
                tray.expanded = true;
            }
        } else if (id === "layoutSwitcher") {
            popouts.currentName = "layouts";
            popouts.currentCenter = Qt.binding(() => ch.mapToItem(root.parent, ch.width / 2, 0).x);
            popouts.hasCurrent = true;
        } else if (id === "activeWindow" && Config.bar.popouts.activeWindow && Config.bar.activeWindow.showOnHover) {
            popouts.currentName = id.toLowerCase();
            popouts.currentCenter = (ch.item as Item).mapToItem(root.parent, (ch.item as Item).width / 2, 0).x ?? 0;
            popouts.hasCurrent = true;
        } else {
            popouts.hasCurrent = false;
        }
    }

    readonly property var workspaceWheel: ({})
    function handleWheel(x: real, angleDelta: point): void {
        const ch = entryAt(x) as EntryWrapper;
        if (ch?.entryId !== "workspaces" || !Config.bar.scrollActions.workspaces) {
            workspaceWheel.rest = 0;
            return;
        }
        const mon = Hypr.monitorFor(screen);
        const delta = Math.abs(angleDelta.x) > Math.abs(angleDelta.y) ? angleDelta.x : angleDelta.y;
        if (!mon || !delta) return;
        if (!WheelSteps.step(workspaceWheel, delta, mon.name)) return;
        const special = mon.lastIpcObject.specialWorkspace?.name;
        if (special)
            Hypr.toggleSpecial(Hypr.trimWsName(special));
        else
            Hypr.stepWorkspace(delta > 0 ? -1 : 1, mon);
    }

    // Geometry follows actual delegates, including dynamically sized trays.
    Repeater {
        model: root.surface==="full" ? 0 : root.surface==="islands" ? 3 : 1
        Rectangle {
            required property int index
            readonly property var bounds: {
                if (root.compact) return [root.inset, root.width-root.inset];
                let zone=0, start=root.width, end=0;
                for (const item of root.rowEntries) {
                    if (item.entryId==="spacer") { ++zone; continue; }
                    if (zone!==index || item.width<=0) continue;
                    start=Math.min(start,item.x-root.spacing);
                    end=Math.max(end,item.x+item.width+root.spacing);
                }
                return [Math.max(0,start),Math.min(root.width,end)];
            }
            x: bounds[0]
            width: Math.max(0,bounds[1]-x)
            y: root.surface==="notch" ? 0 : Math.min(root.height*0.08, 3*Tokens.scale)
            height: Math.max(0,root.height-y*2)
            color: Colours.tPalette.m3surface
            radius: root.surface==="islands" ? Tokens.rounding.medium : height/2
            topLeftRadius: root.surface==="notch" ? 0 : radius
            topRightRadius: topLeftRadius
        }
    }

    RowLayout {
        id: layout
        anchors.leftMargin: root.inset
        anchors.rightMargin: root.inset
        anchors.fill: parent
        spacing: root.spacing

        Repeater {
            id: repeater

            model: ScriptModel {
                values: {
                    const raw = root.Config.bar.entries.values || [];
                    const entries = raw.filter(e => e.enabled && (e.id==="spacer" || PanelLayout.ids.includes(e.id)));
                    if (DesktopFeedback.night.enabled) {
                        const tray = entries.findIndex(e => e.id === "tray");
                        entries.splice(tray < 0 ? entries.length : tray,0,{id:"nightLight",enabled:true});
                    }
                    if (!raw.some(e => e.id === "plugins") && Plugins.enabled.some(p => !!p.entryPoints.barWidget)) {
                        const tray = entries.findIndex(e => e.id === "tray");
                        entries.splice(tray < 0 ? entries.length : tray, 0, {id: "plugins", enabled: true});
                    }
                    if (!raw.some(e => e.id === "notifications") && root.Config.sidebar.enabled && root.Config.bar.showNotifications) {
                        const power = entries.findIndex(e => e.id === "power");
                        entries.splice(power < 0 ? entries.length : power, 0, {id: "notifications", enabled: true});
                    }
                    return entries;
                }
            }

            DelegateChooser {
                role: "id"

                DelegateChoice {
                    roleValue: "spacer"
                    delegate: EntryWrapper {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 8 * Tokens.scale
                    }
                }
                DelegateChoice {
                    roleValue: "tasks"
                    delegate: EntryWrapper {
                        visible: Hypr.stacking
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: root.width * 0.45
                        onXChanged: Qt.callLater(taskList.reportTargets)
                        Tasks {
                            id: taskList
                            objectName: "taskbarTasks"
                            coordinateRoot: root.parent
                            anchors.fill: parent
                            screen: root.screen
                            popouts: root.popouts
                            maxWidth: root.width * 0.45
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "activeWindow"
                    delegate: EntryWrapper {
                        visible: !DockConf.enabled
                        Layout.maximumWidth: root.titleWidth
                        ActiveWindow {
                            objectName: "taskbarActiveWindow"
                            bar: root
                            monitor: Brightness.getMonitorForScreen(root.screen)
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "logo"
                    delegate: EntryWrapper {
                        OsIcon {
                            objectName: "taskbarLogo"
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "workspaces"
                    delegate: EntryWrapper {
                        Item {
                            implicitWidth: workspaces.implicitHeight
                            implicitHeight: workspaces.implicitWidth
                            Workspaces {
                                id: workspaces
                                objectName: "taskbarWorkspaces"
                                screen: root.screen
                                fullscreen: root.fullscreen
                                visible: true
                                y: implicitWidth
                                rotation: -90
                                transformOrigin: Item.TopLeft
                            }
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "layoutSwitcher"
                    delegate: EntryWrapper { LayoutSwitcher { bar: root } }
                }
                DelegateChoice {
                    roleValue: "nightLight"
                    delegate: EntryWrapper {
                        IconButton {
                            icon: "nightlight"
                            isToggle: true
                            checked: !DesktopFeedback.night.paused
                            Accessible.name: Tr.tr("Pause night light")
                            onClicked: DesktopFeedback.update("night",{paused:!DesktopFeedback.night.paused})
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "plugins"
                    delegate: EntryWrapper { PluginBar { screen: root.screen } }
                }
                DelegateChoice {
                    roleValue: "tray"
                    delegate: EntryWrapper {
                        Tray {
                            objectName: "taskbarTray"
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "clock"
                    delegate: EntryWrapper {
                        Clock {
                            objectName: "taskbarClock"
                            screenState: root.screenState
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "statusIcons"
                    delegate: EntryWrapper {
                        StatusIcons {
                            objectName: "taskbarStatusIcons"
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "notifications"
                    delegate: EntryWrapper {
                        NotificationCenterButton {
                            objectName: "taskbarNotificationCenterButton"
                            screenState: root.screenState
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "power"
                    delegate: EntryWrapper {
                        Power {
                            objectName: "taskbarPowerButton"
                            screenState: root.screenState
                        }
                    }
                }
            }
        }
    }

    EntryWrapper {
        id: centeredTitle
        objectName: "taskbarCenteredTitle"
        modelData: ({id: "activeWindow"})
        index: -1
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        visible: false

        ActiveWindow {
            objectName: "taskbarActiveWindow"
            bar: root
            monitor: Brightness.getMonitorForScreen(root.screen)
        }
    }

    component EntryWrapper: Item {
        required property var modelData
        required property int index
        default property Item item
        readonly property string entryId: modelData.id

        Layout.leftMargin: index === 0 ? root.hPadding : 0
        Layout.rightMargin: index === repeater.count - 1 ? root.hPadding : 0
        Layout.alignment: Qt.AlignVCenter

        implicitWidth: item?.implicitWidth ?? 0
        implicitHeight: item?.implicitHeight ?? 0

        children: item
    }
}
