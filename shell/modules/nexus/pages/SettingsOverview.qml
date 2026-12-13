pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common
PageBase {
    id: root
    objectName: "settingsSectionOverview"
    readonly property var section: PageRegistry.section(nState.sectionId)
    readonly property bool home: section.id === "home"
    property bool newsOpen: false
    title: home ? Tr.tr("Settings") : section.label
    pageIcon: section.icon
    pageDescription: section.description
    isSubPage: false
    ColumnLayout {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Tokens.spacing.large
        GridLayout {
            visible: root.home
            Layout.fillWidth: true
            columns: width >= 610 * Tokens.scale ? 2 : 1
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.small
            SettingsLink {
                Layout.columnSpan: SettingsNews.unread.length ? 1 : parent.columns
                objectName: "dailySettings"
                icon: "history"
                tone: 1
                title: Tr.tr("Daily settings")
                description: Tr.tr("Frequently visited settings")
                onClicked: root.nState.openPage("daily")
            }
            SettingsLink {
                visible: SettingsNews.unread.length > 0
                title: Tr.tr("What’s new")
                icon: "star"
                tone: 2
                description: Tr.tr("Unread changes: %1").arg(SettingsNews.unread.length)
                onClicked: root.newsOpen = true
            }
        }
        FeatureError { error: root.home ? SettingsNews.error : "" }
        SettingsSheet {
            title: Tr.tr("What’s new")
            requested: root.home && root.newsOpen
            onDismissed: root.newsOpen = false
            Repeater {
                model: root.newsOpen ? SettingsNews.unread : []
                RowButton {
                    required property var modelData
                    text: modelData.title
                    subtext: PageRegistry.pages[PageRegistry.indexOf(modelData.page)]?.label ?? ""
                    icon: "star"
                    onClicked: {
                        const page = modelData.page;
                        root.newsOpen = false;
                        root.nState.openPage(page);
                    }
                }
            }
        }
        SettingsCard {
            visible: root.home && GlobalConfig.utilities.comfort.settingsPins.length > 0
            title: Tr.tr("Quick access")
            icon: "tune"
            description: Tr.tr("Common settings, one step away")
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 620 * Tokens.scale ? 2 : 1
                columnSpacing: Tokens.spacing.small
                rowSpacing: Tokens.spacing.small
                Repeater {
                    model: root.home ? PageRegistry.entries(GlobalConfig.utilities.comfort.settingsPins) : []
                    SettingsLink {
                        required property var modelData
                        required property int index
                        tone: index % 3
                        objectName: "settings-link-" + modelData.id
                        title: modelData.label
                        unread: SettingsNews.has(modelData.id)
                        description: modelData.description
                        icon: modelData.icon
                        compact: true
                        onClicked: root.nState.openPage(modelData.id)
                    }
                }
            }
        }
        StyledText { visible: root.home; text: Tr.tr("All settings"); font: Tokens.font.title.medium; Accessible.role: Accessible.Heading }
        GridLayout {
            visible: root.home
            Layout.fillWidth: true
            columns: width >= 640 * Tokens.scale ? 2 : 1
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.medium
            Repeater {
                model: root.home ? PageRegistry.sections.slice(1) : []
                SettingsLink {
                    required property var modelData
                    required property int index
                    tone: index % 3
                    objectName: "settings-link-" + modelData.id
                    title: modelData.label
                    unread: SettingsNews.inSection(modelData.id)
                    description: modelData.description
                    icon: modelData.icon
                    onClicked: root.nState.openSection(modelData.id)
                }
            }
        }
        Repeater {
            model: root.home ? [] : root.section.groups
            SettingsCard {
                id: categoryRow; required property var modelData
                title: modelData.label
                icon: root.section.icon
                Repeater {
                    model: PageRegistry.entries(categoryRow.modelData.pages)
                    SettingsLink {
                        required property var modelData
                        required property int index
                        tone: index % 3
                        objectName: "settings-link-" + modelData.id
                        title: modelData.label
                        unread: SettingsNews.has(modelData.id)
                        description: modelData.description
                        icon: modelData.icon
                        compact: true
                        onClicked: root.nState.openPage(modelData.id)
                    }
                }
            }
        }
        Repeater {
            model: root.home ? [] : Plugins.enabled.filter(p=>p.settingsNear && (root.section.id===p.settingsNear || root.section.groups.some(g=>g.pages.includes(p.settingsNear))))
            RowButton {
                required property var modelData
                text: Plugins.title(modelData)
                icon: "extension"
                onClicked: Plugins.open(modelData.id)
            }
        }
        SettingsCard {
            visible: root.section.id === "privacy"
            title: Tr.tr("Application permissions")
            icon: "shield"
            description: Tr.tr("Choose an installed application to manage its permissions, AppArmor profile and startup behaviour.")
            SettingsLink { title: Tr.tr("Installed applications"); icon: "apps"; compact: true; onClicked: root.nState.openPage("apps") }
        }
    }
}
