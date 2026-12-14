pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root
    pageIcon: "dashboard"
    title: Tr.tr("Panels")
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        SettingsHero {
            id: preview
            objectName: "panelOverview"
            visible: !root.compactHeader
            heading: Tr.tr("Statusbar layout")
            hint: Tr.tr("Widgets and their order: left, centre and right")
            readonly property var counts: {
                const zones = [0,0,0];
                let zone = 0;
                for (const entry of Config.bar.entries.values) {
                    if (!entry.enabled) continue;
                    if (entry.id === "spacer") zone = Math.min(2, zone + 1);
                    else zones[zone]++;
                }
                return zones;
            }
            illustration: Rectangle {
                radius: Tokens.rounding.large
                color: Colours.palette.m3surfaceContainer
                Rectangle {
                    anchors { left:parent.left; right:parent.right; top:parent.top; margins:Tokens.spacing.small }
                    height: 22 * Tokens.scale
                    radius: height / 2
                    color: Colours.palette.m3surfaceContainerHighest
                    Repeater {
                        model: preview.counts
                        Row {
                            id: zone
                            required property int modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            x: index === 0 ? Tokens.spacing.small : index === 1 ? (parent.width-width)/2 : parent.width-width-Tokens.spacing.small
                            spacing: 2 * Tokens.scale
                            Repeater {
                                model: Math.min(5, zone.modelData)
                                Rectangle {
                                    width: 7 * Tokens.scale
                                    height: width
                                    radius: width / 2
                                    color: zone.index === 1 ? Colours.palette.m3tertiary : Colours.palette.m3primary
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.spacing.small
                    width: parent.width * 0.5
                    height: parent.height * 0.45
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3secondaryContainer
                }
            }
        }
        NavRow {
            text: Tr.tr("Panel height and widgets")
            subtext: Tr.tr("Panel height, scale, widgets and their order")
            icon: "view_quilt"
            onClicked: root.nState.openSubPage(12)
        }
        SettingsCard {
            title: Tr.tr("Panel settings")
            icon: "dashboard"

            NavRow {
                first: true
                icon: "dashboard"
                text: Tr.tr("Dashboard")
                subtext: Config.dashboard.enabled ? Tr.trCtx("Enabled", "panel status") : Tr.trCtx("Disabled", "panel status")
                onClicked: root.nState.openSubPage(1)
            }

            NavRow {
                icon: "dock_to_bottom"
                text: Tr.tr("Taskbar options")
                subtext: Config.bar.persistent ? Tr.tr("Always visible") : Config.bar.showOnHover ? Tr.tr("Reveal on hover") : Tr.tr("Reveal on drag")
                onClicked: root.nState.openSubPage(2)
            }

            NavRow {
                icon: "apps"
                text: Tr.tr("Launcher")
                subtext: Config.launcher.enabled ? Tr.trCtx("Enabled", "panel status") : Tr.trCtx("Disabled", "panel status")
                onClicked: root.nState.openSubPage(3)
            }

            NavRow {
                icon: "dock_to_right"
                text: Tr.tr("Sidebar")
                subtext: Config.sidebar.enabled ? Tr.trCtx("Enabled", "panel status") : Tr.trCtx("Disabled", "panel status")
                onClicked: root.nState.openSubPage(4)
            }

            NavRow {
                last: true
                icon: "construction"
                text: Tr.tr("Utilities")
                subtext: Config.utilities.enabled ? Tr.trCtx("Enabled", "panel status") : Tr.trCtx("Disabled", "panel status")
                onClicked: root.nState.openSubPage(5)
            }
        }
    }
}
