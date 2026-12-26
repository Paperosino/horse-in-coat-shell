pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Hyprstack
import Hyprstack.Components
import Hyprstack.Config
import qs.components
import qs.services

StyledClippingRect {
    id: root

    required property ShellScreen screen
    required property bool fullscreen

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property bool onSpecial: !!monitor?.lastIpcObject?.specialWorkspace?.name
    readonly property int activeWsId: Hypr.workspaceId(monitor?.activeWorkspace)
    readonly property int activeWsIdx: workspaceIndex(activeWsId)
    readonly property var wsIds: {
        const all = !Hypr.perMonitorWorkspaces && !Config.bar.workspaces.perMonitor;
        const order = Hypr.desktopOrders[monitor?.name] ?? [];
        const parents = {};
        for (const w of Hypr.workspaces.values)
            if (/^hics-fullscreen-\d+-/.test(w.name)) parents[Hypr.workspaceId(w)] = Number(w.name.split("-")[2]);
        const ids = new Set();
        for (const t of Hypr.toplevels.values) {
            const hidden = Hypr.windowState(t).minimized;
            if (!t.workspace || t.lastIpcObject?.pinned || Hypr.isToplevelIgnored(t, GlobalConfig.bar.workspaces.ignoredTags)) continue;
            if (!all && (hidden ? hidden.monitor !== monitor?.name : t.workspace.monitor !== monitor)) continue;
            // A minimized window lives on a private special workspace.
            // Only its numeric home belongs in the ordinary strip.
            if (hidden ? Number(hidden.workspace) > 0 : !t.workspace.name.startsWith("special:"))
                ids.add(Hypr.homeId(t));
        }
        // The special list overlays the ordinary strip and needs a slot even
        // when all mapped windows belong to the special desktop.
        if (onSpecial && !ids.size) ids.add(activeWsId);
        const rank = id => order.includes(id) ? order.indexOf(id) : Infinity;
        return Array.from(ids).sort((a,b) => {
            const left = parents[a] ?? a, right = parents[b] ?? b;
            if (left !== right) return rank(left) - rank(right) || left - right;
            return a === b ? 0 : a === left ? -1 : b === right ? 1 : a-b;
        });
    }

    readonly property var workspaces: {
        const observedItemsdirty = workspaces.itemsDirty;
        return wsIds.map(id => workspaces.itemAtIndex(workspaceIndex(id)));
    }

    property real blur: onSpecial ? 1 : 0

    function workspaceIndex(id: int): int {
        return wsIds.indexOf(id);
    }

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: workspaces.layoutHeight + workspaces.anchors.margins * 2

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.full

    Item {
        anchors.fill: parent
        scale: root.onSpecial ? 0.8 : 1
        opacity: root.onSpecial ? 0 : 1
        enabled: !root.onSpecial
        visible: !root.fullscreen

        layer.enabled: root.blur > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: root.blur
            blurMax: 32
        }

        Loader {
            asynchronous: true
            opacity: Config.bar.workspaces.occupiedBg ? 1 : 0
            active: opacity > 0

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            sourceComponent: OccupiedBg {
                workspaces: root.workspaces
                wsSpacing: workspaces.spacing
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        LazyListView {
            id: workspaces

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.extraSmall
            implicitHeight: contentHeight

            spacing: Tokens.spacing.extraSmall
            removeDuration: Tokens.anim.durations.expressiveDefaultEffects

            model: ScriptModel {
                values: root.wsIds
            }

            delegate: Workspace {
                activeWsId: root.activeWsId
                ws: modelData
                monitor: root.monitor

                displayType: Config.bar.workspaces.displayType
                showWindows: Config.bar.workspaces.showWindows
                iconRules: GlobalConfig.bar.workspaces.workspaceIcons
                activeLabel: Config.bar.workspaces.activeLabel
                occupiedLabel: Config.bar.workspaces.occupiedLabel
                label: Config.bar.workspaces.label
            }
        }

        Loader {
            asynchronous: true
            anchors.left: workspaces.left
            anchors.right: workspaces.right
            z: -1
            active: root.activeWsIdx >= 0 && Config.bar.workspaces.activeIndicator

            sourceComponent: ActiveIndicator {
                activeWs: {
                    const observedItemsdirty = workspaces.itemsDirty;
                    return workspaces.itemAtIndex(root.activeWsIdx) as Workspace;
                }
                mask: workspaces
            }
        }

        MouseArea {
            anchors.fill: workspaces
            onClicked: event => {
                const ws = (workspaces.itemAt(event.x, event.y) as Workspace)?.ws;
                if (!ws || !root.monitor)
                    return;
                if (root.activeWsId !== ws || Hypr.focusedMonitor !== root.monitor)
                    Hypr.focusWorkspace(ws, root.monitor);
                else if (Config.bar.workspaces.activeClick === "overview")
                    Overview.toggle();
                else if (Config.bar.workspaces.activeClick !== "none")
                    Hypr.toggleSpecial("special");
            }
        }

        Behavior on scale {
            Anim {}
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Loader {
        id: specialWs

        anchors.fill: parent

        asynchronous: true
        active: opacity > 0
        opacity: root.onSpecial ? 1 : 0

        sourceComponent: Item {
            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3scrim, Colours.light ? 0 : 0.2)
            }

            SpecialWorkspaces {
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraSmall
                monitor: root.monitor

                scale: 0.5
                Component.onCompleted: scale = Qt.binding(() => root.onSpecial ? 1 : 0.5)

                Behavior on scale {
                    Anim {}
                }
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Behavior on blur {
        Anim {
            type: Anim.StandardSmall
        }
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
