pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root
    objectName: "dailyPage"
    title: Tr.tr("Daily settings")
    pageIcon: "history"
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError { error: SettingsUsage.error }
        SettingsCard {
            title: SettingsUsage.frequent.length ? Tr.tr("Frequently visited settings") : Tr.tr("Useful starting points")
            icon: "history"
            description: SettingsUsage.counting && !SettingsUsage.frequent.length ? Tr.tr("Visit a settings page to add it here.") : ""
            ActionGrid {
                Repeater {
                    model: SettingsUsage.frequent.length ? SettingsUsage.frequent : PageRegistry.entries(["appearance", "shortcuts", "default-apps", "first-steps"])
                    SettingsLink {
                        required property var modelData
                        category: PageRegistry.sectionFor(modelData.id).id
                        title: modelData.label
                        description: modelData.description
                        icon: modelData.icon
                        onClicked: root.nState.openPage(modelData.id)
                    }
                }
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Local history")
            icon: "manage_history"
            enabled: SettingsUsage.ready
            ToggleRow {
                text: Tr.tr("Count visits to settings pages")
                checked: SettingsUsage.counting
                onToggled: {
                    SettingsUsage.counting=checked;
                    if (!checked) SettingsUsage.visits={};
                    SettingsUsage.save();
                }
            }
            ToggleRow {
                text: Tr.tr("Remember settings searches")
                subtext: Tr.tr("Keep five searches locally after opening a result. Click the empty search field to reuse them.")
                checked: SettingsUsage.remember
                onToggled: {
                    SettingsUsage.remember=checked;
                    if (!checked) SettingsUsage.recent=[];
                    SettingsUsage.save();
                }
            }
            ConfirmRow {
                confirmText: Tr.tr("Clear settings history")
                detail: Tr.tr("Clear visits and recent searches on this device.")
                icon:"delete"
                text: Tr.tr("Clear settings history")
                disabled: !SettingsUsage.frequent.length && !SettingsUsage.recent.length
                onConfirmed: SettingsUsage.clear()
            }
        }
    }
}
