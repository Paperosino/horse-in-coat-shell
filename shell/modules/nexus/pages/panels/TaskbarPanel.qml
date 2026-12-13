pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQml.Models
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common
import qs.components.controls

PageBase {
    id: root

    title: Tr.tr("Taskbar")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        // Behaviour
        SettingsCard {
            objectName: "taskbarBehaviour"
            title: Tr.tr("Behaviour")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.tr("Persistent")
                subtext: Tr.tr("Keep the bar visible at all times")
                checked: Config.bar.persistent
                onToggled: GlobalConfig.bar.persistent = checked
            }

            ToggleRow {
                visible: !Config.bar.persistent
                text: Tr.tr("Show the bar on empty desktops")
                checked: Config.bar.smartHide
                onToggled: GlobalConfig.bar.smartHide = checked
            }
            StepperRow {
                visible: !Config.bar.persistent
                label: Tr.tr("Reveal edge (pixels)")
                from: 1
                to: 5
                stepSize: 1
                value: Config.bar.revealPixels
                onMoved: value => GlobalConfig.bar.revealPixels = value
            }
            ToggleRow {
                text: Tr.tr("Show on hover")
                subtext: Tr.tr("Reveal the bar when the cursor reaches the screen edge")
                checked: Config.bar.showOnHover
                onToggled: GlobalConfig.bar.showOnHover = checked
            }

            StepperRow {
                last: true
                label: Tr.tr("Drag threshold")
                subtext: Tr.tr("Pixels dragged before the bar reveals")
                value: Config.bar.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => GlobalConfig.bar.dragThreshold = v
            }

            // Components
        }
        SettingsCard {
            title: Tr.tr("Panel appearance")
            icon: "view_quilt"
            NavRow {
                first: true
                last: true
                icon: "widgets"
                text: Tr.tr("Panel height and widgets")
                subtext: Tr.tr("Height, scale, and one place to arrange panel widgets")
                onClicked: root.nState.openSubPage(12)
            }
        }
        SettingsCard {
            title: Tr.tr("Components")
            icon: "tune"

            NavRow {
                first: true
                icon: "workspaces"
                text: Tr.tr("Workspaces")
                subtext: Tr.tr("Indicators, window icons")
                onClicked: root.nState.openSubPage(6)
            }

            NavRow {
                icon: "web_asset"
                text: Tr.tr("Active window")
                subtext: Tr.tr("Title display, popout")
                onClicked: root.nState.openSubPage(7)
            }

            NavRow {
                icon: "widgets"
                text: Tr.tr("Tray")
                subtext: Tr.tr("System tray icons")
                onClicked: root.nState.openSubPage(8)
            }

            NavRow {
                icon: "signal_cellular_alt"
                text: Tr.tr("Status icons")
                subtext: Tr.tr("Visible indicators")
                onClicked: root.nState.openSubPage(9)
            }

            NavRow {
                last: true
                icon: "schedule"
                text: Tr.tr("Clock")
                subtext: Tr.tr("Date, icon, background")
                onClicked: root.nState.openSubPage(10)
            }

            // Scroll actions
        }
        SettingsCard {
            title: Tr.tr("Scroll actions")
            icon: "tune"

            ToggleRow {
                first: true
                last: true
                text: Tr.tr("Workspaces")
                subtext: Tr.tr("Scroll over the workspace indicator to switch workspaces")
                checked: Config.bar.scrollActions.workspaces
                onToggled: GlobalConfig.bar.scrollActions.workspaces = checked
            }
        }
    }
}
