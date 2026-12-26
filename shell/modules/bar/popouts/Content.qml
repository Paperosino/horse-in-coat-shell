pragma ComponentBehavior: Bound

import "./kblayout"
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Hyprstack.Config
import qs.components
import qs.services

Item {
    id: root

    required property PopoutState popouts
    readonly property Popout currentPopout: viewport.contentItem.children.find(c => c.shouldBeActive) ?? null
    readonly property Item current: currentPopout?.item ?? null

    readonly property real inset: Tokens.padding.large
    implicitWidth: currentPopout ? Math.min(currentPopout.implicitWidth + inset * 2, popouts.screen.width - 2 * inset) : 0
    readonly property real heightLimit: popouts.screen.height * 0.8
    implicitHeight: currentPopout ? Math.min(currentPopout.implicitHeight + inset * 2, heightLimit) : 0

    // Keep the outer membrane attached to its trigger even when a panel
    // needs more space than the output can provide.
    Flickable {
        id: viewport
        anchors.fill: parent
        anchors.margins: root.inset
        clip: contentWidth > width || contentHeight > height
        contentWidth: Math.max(width, root.currentPopout?.implicitWidth ?? 0)
        contentHeight: Math.max(height, root.currentPopout?.implicitHeight ?? 0)
        boundsBehavior: Flickable.StopAtBounds
        interactive: clip
        Connections {
            target: root
            function onCurrentPopoutChanged(): void {
                viewport.contentX = 0;
                viewport.contentY = 0;
            }
        }
        // Loaders remain direct children of the viewport's content item.

        Popout {
            name: "layouts"
            sourceComponent: LayoutModesPopout { popouts: root.popouts }
        }

        Popout {
            name: "activewindow"
            sourceComponent: ActiveWindow {
                popouts: root.popouts
            }
        }

        Popout {
            name: "tasks"
            sourceComponent: TaskPreview {
                popouts: root.popouts
            }
        }

        Popout {
            name: "network"
            sourceComponent: Network {
                availableHeight: root.heightLimit - 2 * root.inset
                popouts: root.popouts
            }
        }

        Popout {
            name: "wirelesspassword"
            sourceComponent: WirelessPassword {
                popouts: root.popouts
                network: root.popouts.pendingNetwork
            }
        }

        Popout {
            name: "bluetooth"
            sourceComponent: Bluetooth {
                popouts: root.popouts
            }
        }

        Popout {name:"operations";sourceComponent:Operations {popouts:root.popouts}}

        Popout {
            name: "battery"
            sourceComponent: Battery {}
        }

        Popout {
            name: "audio"
            sourceComponent: AudioPopout {
                popouts: root.popouts
            }
        }

        Popout {
            name: "kblayout"
            sourceComponent: KbLayout {}
        }

        Popout {
            name: "lockstatus"
            sourceComponent: LockStatus {}
        }

        Repeater {
            model: ScriptModel {
                values: SystemTray.items.values.filter(i => i.hasMenu && i.status !== Status.Passive && !GlobalConfig.bar.tray.hiddenIcons.includes(i.id))
            }

            Popout {
                id: trayMenu

                required property SystemTrayItem modelData

                // Panel-specific filtering and duplicate application IDs make indices unsafe.
                name: "traymenu"
                selected: modelData !== null && modelData === root.popouts.trayTarget
                sourceComponent: trayMenuComp

                Connections {
                    function onHasCurrentChanged(): void {
                        if (root.popouts.hasCurrent && trayMenu.shouldBeActive) {
                            trayMenu.sourceComponent = null;
                            trayMenu.sourceComponent = trayMenuComp;
                        }
                    }

                    target: root.popouts
                }

                Component {
                    id: trayMenuComp

                    TrayMenu {
                        popouts: root.popouts
                        trayItem: trayMenu.modelData?.menu ?? null
                    }
                }
            }
        }
    }

    component Popout: Loader {
        id: popout

        required property string name
        property bool selected: true
        readonly property bool privatePreview: (name === "tasks" || name === "activewindow")
            && Presentation.privateOn(root.popouts.screen)
        visible: !privatePreview
        readonly property bool shouldBeActive: selected && root.popouts.currentName === name && !privatePreview
        property bool ready: true

        anchors.centerIn: parent

        enabled: shouldBeActive && root.popouts.hasCurrent
        scale: GlobalConfig.appearance.reducedMotion || name === "tasks" ? 1 : 0.975 + 0.025 * opacity
        opacity: 0
        active: false

        states: State {
            name: "active"
            when: popout.shouldBeActive

            PropertyChanges {
                popout.active: true
                popout.opacity: 1
            }
        }

        transitions: [
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        property: "opacity"
                        type: Anim.DefaultEffects
                        duration: popout.name === "tasks" ? 0 : popout.Tokens.anim.durations.expressiveDefaultEffects
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            },
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        property: "opacity"
                        type: Anim.SlowEffects
                        duration: popout.name === "tasks" ? 0 : popout.Tokens.anim.durations.expressiveSlowEffects
                    }
                }
            }
        ]
    }
}
