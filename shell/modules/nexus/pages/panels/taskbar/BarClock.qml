pragma ComponentBehavior: Bound

import qs.services
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Clock")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large
        SettingsHero {
            objectName: "hero-BarClock"
            visible: !root.compactHeader
            heading: Tr.tr("Your clock, live")
            hint: Tr.tr("Choose the details to show next to the time.")
            illustration: WidgetSample {
                symbols: Config.bar.clock.showIcon ? ["schedule"] : []
                background: Config.bar.clock.background
                monochrome: true
                stacked: Config.bar.clock.showDate
                caption: Time.hourStr + ":" + Time.minuteStr + (Config.bar.clock.showSeconds ? ":" + Time.format("ss") : "") + (Units.twelveHourClock ? " " + Time.amPmStr.toLowerCase() : "") + (Config.bar.clock.showDate ? "\n" + Time.format("ddd d") : "")
            }
        }

        ToggleRow {
            first: true
            text: Tr.trCtx("Background", "taskbar clock: draw a background behind the clock")
            checked: Config.bar.clock.background
            onToggled: GlobalConfig.bar.clock.background = checked
        }

        ToggleRow {
            text: Tr.tr("Show date")
            checked: Config.bar.clock.showDate
            onToggled: GlobalConfig.bar.clock.showDate = checked
        }

        ToggleRow {
            text: Tr.tr("Show icon")
            checked: Config.bar.clock.showIcon
            onToggled: GlobalConfig.bar.clock.showIcon = checked
        }

        ToggleRow {
            last: true
            text: Tr.tr("Show seconds")
            checked: Config.bar.clock.showSeconds
            onToggled: GlobalConfig.bar.clock.showSeconds = checked
        }
    }
}
