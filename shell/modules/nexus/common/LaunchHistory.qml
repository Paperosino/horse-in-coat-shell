pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.I18n
import qs.components
import qs.services

SettingsForm {
    id: root
    objectName: "launchHistory"
    title: Tr.tr("Recent failures")
    description: Tr.tr("Application and shell failures from the last seven days")
    icon: "history"
    onExpandedChanged: if (expanded) LaunchIssues.refresh()
    FeatureError { error: LaunchIssues.error || (LaunchIssues.unavailable ? Tr.tr("Journal unavailable. Only saved events are shown.") : "") }
    RowButton {
        text: Tr.tr("Refresh")
        icon: "refresh"
        disabled: LaunchIssues.busy
        onClicked: LaunchIssues.refresh()
    }
    StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: Tr.tr("No recent failures recorded.")
        visible: !LaunchIssues.rows.length && !LaunchIssues.busy && !LaunchIssues.error && !LaunchIssues.unavailable
    }
    Repeater {
        model: root.expanded ? LaunchIssues.rows : []
        delegate: SettingsCard {
            id: failure
            required property var modelData
            title: LaunchIssues.title(modelData.name)
            badge: Qt.formatDateTime(new Date(modelData.stamp / 1000), "dd.MM hh:mm")
            description: LaunchIssues.labels[modelData.key] ?? LaunchIssues.labels.service
            collapsible: true
            expanded: false
            icon: "error"
            InfoRow {
                label: Tr.tr("Technical details")
                value: Qt.formatDateTime(new Date(failure.modelData.stamp / 1000), "dd.MM.yyyy hh:mm:ss")
                       + "\n" + failure.modelData.name + "\n" + failure.modelData.key + " · " + failure.modelData.detail
            }
        }
    }
}
