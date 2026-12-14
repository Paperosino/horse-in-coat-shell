pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Active window")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large
        SettingsHero {
            objectName: "hero-BarActiveWindow"
            visible: !root.compactHeader
            heading: Tr.tr("Title and application")
            hint: Tr.tr("Try reversing the order using a sample window.")
            warm: true
            illustration: WidgetSample {
                symbols: ["settings"]
                stacked: !Config.bar.activeWindow.compact
                caption: Config.bar.activeWindow.compact ? Tr.tr("Clock") : Config.bar.activeWindow.inverted ? "hics\n" + Tr.tr("Clock") : Tr.tr("Clock") + "\nhics"
            }
        }

        ToggleRow {
            first: true
            text: Tr.trCtx("Compact", "taskbar active window layout")
            checked: Config.bar.activeWindow.compact
            onToggled: GlobalConfig.bar.activeWindow.compact = checked
        }

        ToggleRow {
            text: Tr.trCtx("Inverted", "taskbar active window: swap the title and class order")
            checked: Config.bar.activeWindow.inverted
            onToggled: GlobalConfig.bar.activeWindow.inverted = checked
        }

        ToggleRow {
            text: Tr.tr("Show on hover")
            subtext: Tr.tr("Only show the active window title while hovering")
            checked: Config.bar.activeWindow.showOnHover
            onToggled: GlobalConfig.bar.activeWindow.showOnHover = checked
        }

        ToggleRow {
            last: true
            text: Tr.tr("Popout on hover")
            subtext: Tr.tr("Show a window details popout when hovering")
            checked: Config.bar.popouts.activeWindow
            onToggled: GlobalConfig.bar.popouts.activeWindow = checked
        }
    }
}
