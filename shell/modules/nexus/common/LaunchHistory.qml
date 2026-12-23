pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.I18n
import qs.components
import qs.services

SettingsForm {
    id: root
    property bool showMaster: true
    objectName: "launchHistory"
    title: Tr.tr("Recent failures")
    description: Tr.tr("Application and shell failures from the last seven days")
    icon: "history"
    onExpandedChanged: if (expanded) LaunchIssues.refresh()
    FeatureError { error: LaunchIssues.repairUnavailable ? Tr.tr("Repair history unavailable. Check your user state directory.") : "" }
    ToggleRow {
        visible: root.showMaster
        text: Tr.tr("Automatically apply reversible fixes")
        subtext: Tr.tr("Repair personal shortcuts and create missing private folders. Undo here for seven days.")
        checked: LaunchIssues.automatic
        enabled: !LaunchIssues.busy
        onToggled: LaunchIssues.setAutomatic(checked)
    }
    Repeater {
        model: root.expanded ? LaunchIssues.repairs : []
        delegate: RowButton {
            required property var modelData
            text: Tr.tr("Undo repair") + " · " + LaunchIssues.title(modelData.name)
            subtext: LaunchIssues.explanation(modelData)
            icon: "undo"
            disabled: LaunchIssues.busy
            onClicked: LaunchIssues.undo(modelData)
        }
    }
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
            id: incidentCard
            required property var modelData
            title: LaunchIssues.title(modelData.name)
            badge: Qt.formatDateTime(new Date(modelData.stamp / 1000), "dd.MM hh:mm")
            description: LaunchIssues.labels[modelData.key] ?? LaunchIssues.labels.service
            collapsible: true
            expanded: false
            icon: "error"
            Loader {
                Layout.fillWidth: true
                active: incidentCard.expanded
                sourceComponent: IssueActions { issue: incidentCard.modelData }
            }
        }
    }
}
