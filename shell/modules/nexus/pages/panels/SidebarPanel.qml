pragma ComponentBehavior: Bound

import QtQuick
import qs.components
import qs.services
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Sidebar")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large
        SettingsHero {
            objectName: "hero-SidebarPanel"
            visible: !root.compactHeader
            heading: Tr.tr("Drag from the edge")
            hint: Tr.tr("A longer drag helps avoid opening the sidebar by accident.")
            warm: true
            illustration: Rectangle {
                radius: Tokens.rounding.medium
                color: Colours.palette.m3surfaceContainer
                Rectangle {
                    anchors { right: parent.right; top: parent.top; margins: Tokens.spacing.small }
                    width: parent.width * 0.28
                    height: parent.height * 0.8
                    radius: Tokens.rounding.small
                    color: Colours.palette.m3primary
                    opacity: Config.sidebar.enabled ? 1 : 0.25
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    text: "arrow_back"
                    color: Colours.palette.m3onSurface
                    fontStyle: Tokens.font.icon.large
                }
            }
        }

        SettingsCard {
            title: Tr.tr("General")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.trCtx("Enabled", "toggle label")
                checked: Config.sidebar.enabled
                onToggled: GlobalConfig.sidebar.enabled = checked
            }

            StepperRow {
                last: true
                label: Tr.tr("Drag threshold")
                subtext: Tr.tr("Pixels dragged before the sidebar opens")
                value: Config.sidebar.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => GlobalConfig.sidebar.dragThreshold = v
            }
        }
    }
}
