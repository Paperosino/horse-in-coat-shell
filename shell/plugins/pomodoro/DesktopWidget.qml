import QtQuick
import Hyprstack.I18n
import Hyprstack.Config
import qs.components
import qs.components.controls
Column {
    required property var pluginApi
    id: widgetRoot; readonly property var timer: pluginApi.mainInstance
    spacing: Tokens.spacing.small
    StyledText { text: widgetRoot.timer?.breakTime ? Tr.tr("Break") : Tr.tr("Focus"); font: Tokens.font.title.medium }
    StyledText { text: Math.floor((widgetRoot.timer?.remaining ?? 1500) / 60) + ":" + String((widgetRoot.timer?.remaining ?? 1500) % 60).padStart(2, "0"); font: Tokens.font.title.large }
    Row {
        spacing: Tokens.spacing.small
        TextButton { text: widgetRoot.timer?.active ? Tr.tr("Pause") : Tr.tr("Start"); onClicked: widgetRoot.timer?.toggle() }
        TextButton { text: Tr.tr("Reset"); onClicked: widgetRoot.timer?.reset() }
    }
}
