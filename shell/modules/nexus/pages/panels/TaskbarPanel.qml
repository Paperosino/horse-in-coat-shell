pragma ComponentBehavior: Bound

import QtQuick
import qs.components
import qs.services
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
        SettingsHero {
            objectName: "hero-TaskbarPanel"
            visible: !root.compactHeader
            heading: Tr.tr("Reveal the panel")
            hint: Tr.tr("Keep it visible or reveal it from the edge of the screen.")
            illustration: Rectangle {
                radius: Tokens.rounding.medium
                color: Colours.palette.m3surfaceContainer
                Rectangle {
                    anchors { right: parent.right; top: parent.top; margins: Tokens.spacing.small }
                    width: parent.width * 0.92
                    height: parent.height * 0.2
                    radius: Tokens.rounding.small
                    color: Colours.palette.m3primary
                    opacity: GlobalConfig.bar.persistent ? 1 : 0.24
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    text: "arrow_upward"
                    color: Colours.palette.m3onSurface
                    fontStyle: Tokens.font.icon.large
                }
            }
        }

        // Behaviour
        SettingsCard {
            objectName: "taskbarBehaviour"
            title: Tr.tr("Behaviour")
            icon: "tune"

            SchemaGroup {
                stateModel: root.nState
                source: GlobalConfig.bar
                rows: [
                    {key:"persistent", ctl:"sw", label:"Persistent", desc:"Keep the bar visible at all times"},
                    {key:"smartHide", ctl:"sw", label:"Show the bar on empty desktops", when:bar=>!bar.persistent},
                    {key:"revealPixels", ctl:"step", label:"Reveal edge (pixels)", lo:1, hi:5, when:bar=>!bar.persistent},
                    {key:"showOnHover", ctl:"sw", label:"Show on hover", desc:"Reveal the bar when the cursor reaches the screen edge"},
                    {key:"dragThreshold", ctl:"step", label:"Drag threshold",
                     desc:"Pixels dragged before the bar reveals", lo:0, hi:200, step:5}
                ]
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
            collapsible: true
            expanded: false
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
