pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Hyprstack.Config
import qs.components
import qs.components.containers
import qs.modules.extensions
import qs.services

Variants {
    model: Screens.screens.filter(s => GlobalConfig.forScreen(s.name).background.enabled)

    StyledWindow {
        id: win

        required property ShellScreen modelData

        screen: modelData
        readonly property string outputName: screen?.name ?? ""
        name: "background"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        // A restarted external renderer maps last on Background. Keep icons above it.
        WlrLayershell.layer: contentItem.Config.background.wallpaperEnabled && LiveWallpapers.forScreen(outputName).kind !== "engine"
            ? WlrLayer.Background : WlrLayer.Bottom
        // Mapping an on-demand layer can take the seat from an existing client.
        // Enable desktop keyboard interaction only after the layer has mapped.
        property bool mappedOnce: false
        Connections {
            target: win.mappedOnce ? null : win.contentItem.Window.window
            function onFrameSwapped(): void { win.mappedOnce = true; }
        }
        WlrLayershell.keyboardFocus: mappedOnce && Hypr.focusReady && !Presentation.privateOn(win.screen) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: contentItem.Config.background.wallpaperEnabled && LiveWallpapers.forScreen(outputName).kind !== "engine" ? "black" : "transparent"
        // The engine may be selected after mapping. The surface format is immutable.
        surfaceFormat.opaque: false

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        ShellState.ComponentRef {
            screen: win.screen
            slot: "background"
            component: win
        }

        Item {
            id: behindClock

            anchors.fill: parent

            Loader {
                id: wallpaperObject

                asynchronous: true

                anchors.fill: parent
                active: !!win.screen && Config.background.wallpaperEnabled && (LiveWallpapers.forScreen(win.outputName).kind === "static" || LiveWallpapers.forScreen(win.outputName).kind === "engine" && !LiveWallpapers.videoSource(LiveWallpapers.forScreen(win.outputName)).toString() && !LiveWallpapers.engineRunning[win.outputName])

                sourceComponent: Wallpaper {}
            }

            LiveWallpaper {
                anchors.fill: parent
                screen: win.screen
                visible: Config.background.wallpaperEnabled
            }

            Visualiser {
                anchors.fill: parent
                screen: win.modelData
                wallpaper: wallpaperObject
            }
        }

        Loader {
            id: desktopGrid
            objectName: "desktopIconGrid"
            z: 2
            anchors.fill:parent
            readonly property var bar: ShellState.componentsFor(win.screen)?.bar
            readonly property real edgeGap: 16 * Tokens.scale
            anchors.topMargin: edgeGap + (bar && !bar.atBottom ? bar.contentWidth : 0) + ExtraPanels.inset(win.outputName,"top") + (DockConf.enabled && DockConf.position === "top" ? (DockConf.iconSize+32)*Tokens.scale : 0)
            anchors.leftMargin:(DockConf.enabled&&DockConf.position==="left"?DockConf.iconSize+40:20)*Tokens.scale
            anchors.rightMargin:(DockConf.enabled&&DockConf.position==="right"?DockConf.iconSize+40:20)*Tokens.scale
            anchors.bottomMargin:edgeGap + (bar?.atBottom ? bar.contentWidth : 0) + ExtraPanels.inset(win.outputName,"bottom") + (DockConf.enabled&&DockConf.position==="bottom" ? (DockConf.iconSize+32)*Tokens.scale : 0)
            // Desktop shortcuts must not bleed through translucent fullscreen clients.
            // Keep the model and selection alive while hiding both paint and input.
            readonly property var monitor: Hypr.monitorFor(win.screen)
            readonly property string special: monitor?.lastIpcObject?.specialWorkspace?.name ?? ""
            readonly property var workspace: special ? Hypr.workspaces.values.find(ws => ws.name === special) : monitor?.activeWorkspace
            visible: !(workspace?.toplevels.values.some(t => t.lastIpcObject?.fullscreen > 1 && !Hypr.isMinimized(t)) ?? false)
            active:DesktopIcons.onScreen(win.screen)
            sourceComponent:DesktopFileView {screen:win.screen}
        }

        SettingsContextMenu {
            id: desktopMenu
            actions: [{label:"Desktop settings",icon:"wallpaper",page:"appearance"},
                {label:"Edit desktop widgets",icon:"widgets",action:()=>DesktopWidgets.editing=true},
                {label:"Display settings",icon:"monitor",page:"display"},
                {label:"Panel settings",icon:"view_week",page:"statusbar-layout"}]
        }
        TapHandler {
            enabled: !DesktopIcons.onScreen(win.screen) && !Presentation.privateOn(win.screen)
            acceptedButtons: Qt.RightButton
            onTapped: point => desktopMenu.openAt(win.contentItem, point.position.x, point.position.y, false)
        }

        PluginDesktop {
            z: DesktopWidgets.editing ? 3 : 0
            anchors.fill: desktopGrid
            visible: desktopGrid.visible && !Presentation.privateOn(win.screen)
            screen: win.screen
        }

        Loader {
            id: clockLoader

            asynchronous: true
            active: Config.background.desktopClock.enabled

            anchors.margins: Tokens.padding.extraLargeIncreased
            anchors.leftMargin: Tokens.padding.extraLargeIncreased + Tokens.sizes.bar.innerWidth + Math.max(Tokens.padding.small, (Config.border.thickness * Tokens.scale))

            state: Config.background.desktopClock.position
            states: [
                State {
                    name: "top-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "top-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "top-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "middle-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "middle-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "middle-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "bottom-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "bottom-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "bottom-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                    }
                }
            ]

            transitions: Transition {
                AnchorAnim {}
            }

            sourceComponent: DesktopClock {
                wallpaper: behindClock
                absX: clockLoader.x
                absY: clockLoader.y
            }
        }
        Image {
            anchors.fill: parent
            asynchronous: true
            cache: false
            clip: true
            readonly property var settings: LiveWallpapers.forScreen(win.outputName)
            source: Config.background.wallpaperEnabled && !Presentation.privateOn(win.screen)
                ? StageDepth.subject(win.outputName) : ""
            fillMode: settings.kind === "static" ? Image.PreserveAspectCrop
                : settings.scaling === "fit" ? Image.PreserveAspectFit
                : settings.scaling === "stretch" ? Image.Stretch : Image.PreserveAspectCrop
        }
    }
}
