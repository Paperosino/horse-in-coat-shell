import Hyprstack.Config
import Hyprstack.I18n
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    readonly property list<MenuItem> positionItems: [
        MenuItem {
            text: Tr.tr("Bottom")
            icon: "arrow_downward"
            value: "bottom"
        },
        MenuItem {
            text: Tr.tr("Top")
            icon: "arrow_upward"
            value: "top"
        },
        MenuItem {
            text: Tr.tr("Left")
            icon: "arrow_back"
            value: "left"
        },
        MenuItem {
            text: Tr.tr("Right")
            icon: "arrow_forward"
            value: "right"
        }
    ]
    readonly property list<MenuItem> buttonPositionItems: [
        MenuItem {
            text: Tr.tr("Before applications")
            value: "start"
        },
        MenuItem {
            text: Tr.tr("After applications")
            value: "end"
        }
    ]
    readonly property list<MenuItem> middleClickItems: [
        MenuItem { text: Tr.tr("Close window"); value: "close" },
        MenuItem { text: Tr.tr("Open new window"); value: "launch" },
        MenuItem { text: Tr.tr("Do nothing"); value: "none" }
    ]

    pageIcon: "dock_to_bottom"
    title: Tr.tr("Dock")

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        SettingsCard {
            title: Tr.tr("Behaviour")
            icon: "dock_to_bottom"

            ToggleRow {
                first: true
                text: Tr.tr("Enable dock")
                subtext: Tr.tr("Pinned apps, app list")
                checked: DockConf.enabled
                onToggled: DockConf.setEnabled(checked)
            }

            ToggleRow {
                objectName: "dockAutoHide"
                text: Tr.tr("Automatically hide the dock")
                subtext: Tr.tr("Move the pointer to the dock edge to reveal it")
                checked: DockConf.autoHide
                enabled: DockConf.enabled
                onToggled: DockConf.setAutoHide(checked)
            }
            ToggleRow {
                objectName: "dockCycleWindows"
                text: Tr.tr("Cycle through windows")
                subtext: Tr.tr("Click an app icon again to switch to its next window")
                checked: DockConf.cycleWindows
                enabled: DockConf.enabled
                onToggled: DockConf.setCycleWindows(checked)
            }
            SelectRow {
                objectName: "dockMiddleClick"
                label: Tr.tr("Middle button")
                subtext: Tr.tr("On app icons in the dock and taskbar")
                menuItems: root.middleClickItems
                active: root.middleClickItems.find(item => item.value === DockConf.middleClick)
                onSelected: item => DockConf.setMiddleClick(item.value)
            }
            ToggleRow {
                text: Tr.tr("Window previews in the dock menu")
                subtext: Tr.tr("Hover over a window title for one second to see its preview")
                enabled: DockConf.enabled
                checked: DockConf.windowPreviews
                onToggled: DockConf.setWindowPreviews(checked)
            }
            SelectRow {
                label: Tr.tr("Position")
                menuItems: root.positionItems
                active: root.positionItems.find(item => {
                    return item.value === DockConf.position;
                })
                onSelected: item => {
                    return DockConf.setPosition(item.value);
                }
            }

            SelectRow {
                label: Tr.tr("App menu button")
                menuItems: root.buttonPositionItems
                active: DockConf.menuButtonPosition === "start" ? root.buttonPositionItems[0] : root.buttonPositionItems[1]
                onSelected: item => {
                    return DockConf.setMenuButtonPosition(item.value);
                }
            }

            StepperRow {
                label: Tr.tr("Icon size")
                subtext: Tr.tr("Size of dock icons (px)")
                value: DockConf.iconSize
                from: 32
                to: 64
                stepSize: 4
                onMoved: v => {
                    return DockConf.setIconSize(v);
                }
            }

            InfoRow {
                last: true
                label: Tr.tr("Pinned apps")
                value: Tr.trN("%n pinned app", "%n pinned apps", Taskbar.pinned.length)
            }
        }

        SettingsCard {
            title: Tr.tr("Notification badges"); icon: "notifications"
            description: Tr.tr("Applications can publish their unread count. Otherwise, the dock can show unread notifications kept by the shell. Counts are hidden on presentation screens.")
            ToggleRow {text: Tr.tr("Show badges on application icons"); checked: DockConf.notificationBadges; onToggled: DockConf.setBadges(checked, DockConf.badgeSource)}
            GenericSettingRow {spec: ({label: "Badge source", type: "choice", choices: [{value:"both",label:"Application count, with notification fallback"},{value:"applications",label:"Application integrations only"},{value:"notifications",label:"Unread shell notifications only"}],value:DockConf.badgeSource}); onEdited:value=>DockConf.setBadges(DockConf.notificationBadges,value)}
        }
        SettingsCard {
            title: Tr.tr("Dock animations")
            description: Tr.tr("An elastic wave lifts neighbouring icons inside one liquid surface. Window transitions land on their application icon.")
            icon: "animation"
            badge: "Expressive"

            DockMotionPreview {
                Layout.fillWidth: true
            }

            ToggleRow {
                text: Tr.tr("Liquid dock")
                subtext: Tr.tr("Lift icons and stretch the shared membrane towards the pointer")
                checked: DockConf.animations
                onToggled: DockConf.setMotion("animations", checked)
            }

            ToggleRow {
                text: Tr.tr("Minimize and restore windows")
                subtext: Tr.tr("Spring window transitions and icon absorption in stacking mode")
                checked: DockConf.windowAnimations
                onToggled: DockConf.setMotion("windowAnimations", checked)
            }

            StepperRow {
                label: Tr.tr("Icon lift")
                subtext: Tr.tr("Height of the wave (dp)")
                value: DockConf.lift
                from: 8
                to: 40
                stepSize: 2
                onMoved: v => {
                    return DockConf.setMotion("lift", v);
                }
            }

            StepperRow {
                label: Tr.tr("Magnification")
                subtext: Tr.tr("Maximum icon scale (%)")
                value: Math.round(DockConf.magnification * 100)
                from: 100
                to: 150
                stepSize: 5
                onMoved: v => {
                    return DockConf.setMotion("magnification", v / 100);
                }
            }

            StepperRow {
                label: Tr.tr("Wave spread")
                subtext: Tr.tr("How far neighbouring icons follow the pointer (dp)")
                value: DockConf.spread
                from: 36
                to: 120
                stepSize: 4
                onMoved: v => {
                    return DockConf.setMotion("spread", v);
                }
            }

            StepperRow {
                label: Tr.tr("Spring damping")
                subtext: Tr.tr("Higher values make the landing calmer (%)")
                value: Math.round(DockConf.damping * 100)
                from: 55
                to: 100
                stepSize: 5
                onMoved: v => {
                    return DockConf.setMotion("damping", v / 100);
                }
            }

            StepperRow {
                label: Tr.tr("Window transition duration")
                subtext: Tr.tr("Minimize and restore timing (ms)")
                value: DockConf.animationDuration
                from: 240
                to: 700
                stepSize: 20
                onMoved: v => {
                    return DockConf.setMotion("animationDuration", v);
                }
            }

            RowButton {
                text: Tr.tr("Reset dock animations")
                icon: "restart_alt"
                onClicked: DockConf.resetMotion()
            }

            InfoRow {
                label: Tr.tr("Accessibility")
                value: Tr.tr("Reduce motion disables the wave and window travel")
            }
        }
    }
}
