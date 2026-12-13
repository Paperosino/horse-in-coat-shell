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
    function shortcutDescription(page: var): string {
        switch (page.id) {
        case "network":
            return Nmcli.isConnected ? Nmcli.activeConnection || Nmcli.activeInterface || Tr.tr("Connected") : Tr.tr("Disconnected");
        case "audio":
            return !Audio.sink ? Tr.trCtx("No output devices", "no audio outputs")
                : Audio.muted ? Tr.trCtx("Muted", "audio output muted") : Tr.tr("Volume") + "  ·  " + Math.round(Audio.volume * 100) + "%";
        case "display": {
            const screen = nState.screen;
            if (screen) return screen.name + "  ·  " + screen.width + " × " + screen.height;
            break;
        }
        }
        return page.description;
    }
    title: home ? Tr.tr("Settings home") : section.label
    pageIcon: section.icon
    pageDescription: section.description
    isSubPage: false
    ColumnLayout {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Tokens.spacing.large
        Loader {
            Layout.fillWidth: true
            active: root.home
            visible: active
            sourceComponent: DeviceOverview { nState: root.nState }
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
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 620 * Tokens.scale ? 2 : 1
                columnSpacing: Tokens.spacing.small
                rowSpacing: Tokens.spacing.small
                Repeater {
                    model: root.home ? PageRegistry.entries(GlobalConfig.utilities.comfort.settingsPins) : []
                    SettingsLink {
                        required property var modelData
                        objectName: "settings-link-" + modelData.id
                        title: modelData.label
                        description: root.shortcutDescription(modelData)
                        icon: modelData.icon
                        category: PageRegistry.sectionFor(modelData.id).id
                        compact: true
                        onClicked: root.nState.openPage(modelData.id)
                    }
                }
            }
        }
        Flow {
            visible: root.home
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            IconTextButton {
                objectName: "dailySettings"
                icon: "history"
                type: IconTextButton.Text
                text: Tr.tr("Daily settings")
                SettingsHint { showing: parent.hovered; message: Tr.tr("Frequently visited settings") }
                onClicked: root.nState.openPage("daily")
            }
            IconTextButton {
                visible: SettingsNews.unread.length > 0
                icon: "auto_awesome"
                type: IconTextButton.Text
                text: Tr.tr("What’s new") + "  ·  " + SettingsNews.unread.length
                SettingsHint { showing: parent.hovered; message: Tr.tr("Unread changes: %1").arg(SettingsNews.unread.length) }
                onClicked: root.newsOpen = true
            }
        }
        StyledText { visible: root.home && !root.nState.categoriesVisible; text: Tr.tr("All settings"); font: Tokens.font.title.medium; Accessible.role: Accessible.Heading }
        GridLayout {
            visible: root.home && !root.nState.categoriesVisible
            Layout.fillWidth: true
            columns: width >= 640 * Tokens.scale ? 2 : 1
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.medium
            Repeater {
                model: root.home && !root.nState.categoriesVisible ? PageRegistry.sections.slice(1) : []
                SettingsLink {
                    required property var modelData
                    objectName: "settings-link-" + modelData.id
                    title: modelData.label
                    description: modelData.description
                    icon: modelData.icon
                    category: modelData.id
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
                        objectName: "settings-link-" + modelData.id
                        title: modelData.label
                        description: modelData.description
                        icon: modelData.icon
                        category: PageRegistry.sectionFor(modelData.id).id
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
