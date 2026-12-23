pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Hyprstack.Services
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
    readonly property string featuredId: ({
        system: "display", devices: "bluetooth", personalisation: "appearance",
        applications: "apps", language: "region", privacy: "apps", maintenance: "desktop-health"
    })[section.id] ?? ""
    readonly property var featured: PageRegistry.entries([featuredId])[0]
    readonly property var pins: PageRegistry.entries(GlobalConfig.utilities.comfort.settingsPins)
    readonly property var quick: pins.length ? pins : PageRegistry.entries(["network", "audio", "display", "windows"])

    function featuredHint(): string {
        switch (section.id) {
        case "devices":
            if (!Bluetooth.defaultAdapter) return Tr.tr("No Bluetooth adapter available");
            if (!Bluetooth.defaultAdapter.enabled) return Tr.tr("Bluetooth disabled");
            return Tr.tr("Connected devices") + "  ·  " + Bluetooth.devices.values.filter(d => d.connected).length;
        case "personalisation":
            return [Tr.tr("Shell scale") + " " + Math.round(GlobalConfig.appearance.scale * 100) + "%",
                LayoutModes.modes.find(m => m.id === LayoutModes.mode)?.label].filter(Boolean).join("  ·  ");
        case "applications":
            return Tr.tr("Applications · %1").arg(ApplicationCatalogue.applications.values.length);
        case "privacy":
            return Tr.tr("Choose an installed application to manage its permissions, AppArmor profile and startup behaviour.");
        case "language":
            return [Qt.locale(Tr.language).nativeLanguageName, KeyboardConf.layoutCodes.join(" · ").toUpperCase()].filter(Boolean).join("  ·  ");
        case "maintenance":
            return [Tr.tr("No sound or microphone"), Tr.tr("No internet"), Tr.tr("Screen sharing does not work")].join("  ·  ");
        default:
            return featured ? shortcutDescription(featured) : "";
        }
    }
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
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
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
            visible: root.home
            title: Tr.tr("Quick access")
            icon: "bolt"
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 620 * Tokens.scale ? 2 : 1
                columnSpacing: Tokens.spacing.small
                rowSpacing: Tokens.spacing.small
                Repeater {
                    model: root.home ? root.quick : []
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
        Loader {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: active
            active: !root.home && !!root.featured
            sourceComponent: SettingsHero {
                id: spotlight
                objectName: "sectionHero-" + root.section.id
                heading: (root.section.id === "applications" ? Tr.tr("All apps")
                    : root.section.id === "privacy" ? Tr.tr("Application permissions")
                    : root.featured?.label ?? "") + "   ›"
                hint: root.featuredHint()
                warm: ["personalisation", "privacy", "language"].includes(root.section.id)
                illustration: {
                    switch (root.section.id) {
                    case "system": return displayArt;
                    case "personalisation": return paletteArt;
                    case "language": return languageArt;
                    default: return symbolsArt;
                    }
                }
                Component {
                    id: displayArt
                    Item {
                        DesktopPreview { anchors.centerIn: parent; width: Math.min(parent.width, parent.height / 0.66) }
                    }
                }
                Component {
                    id: paletteArt
                    Row {
                        spacing: -10 * Tokens.scale
                        leftPadding: Math.max(0, (width - 162 * Tokens.scale) / 2)
                        Repeater {
                            model: [Colours.palette.m3primary, Colours.palette.m3secondary, Colours.palette.m3tertiary]
                            Rectangle {
                                required property color modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: 60 * Tokens.scale
                                height: width
                                radius: width / 2
                                color: modelData
                                border.color: spotlight.color
                                border.width: 3 * Tokens.scale
                            }
                        }
                    }
                }
                Component {
                    id: languageArt
                    Item {
                        StyledText { anchors.centerIn: parent; text: "Aa   Яя"; font: Tokens.font.headline.medium; color: spotlight.ink }
                    }
                }
                Component {
                    id: symbolsArt
                    WidgetSample {
                        symbols: ({
                            devices: ["headphones", "bluetooth", "mouse"],
                            applications: ["apps", "open_in_new", "play_circle"],
                            maintenance: ["volume_up", "wifi", "screen_share"],
                            privacy: ["lock", "shield", "key"]
                        })[root.section.id] ?? []
                        compact: true
                    }
                }
                transform: ButtonPress { input: openPage; down: openPage.motionPressed }
                StateLayer {
                    id: openPage
                    keyboardFocusable: true
                    Accessible.role: Accessible.Button
                    Accessible.name: spotlight.heading
                    Accessible.description: spotlight.hint
                    onClicked: root.nState.openPage(root.featuredId)
                }
            }
        }
        Repeater {
            model: root.home ? [] : root.section.groups
            SettingsCard {
                id: categoryRow; required property var modelData
                title: modelData.label
                icon: root.section.icon
                ActionGrid {
                    id: links
                    columns: width >= 620 * Tokens.scale && groupPages.count > 1 ? 2 : 1
                    Repeater {
                        id: groupPages
                        model: PageRegistry.entries(categoryRow.modelData.pages.filter(id => id !== root.featuredId))
                        SettingsLink {
                            required property var modelData
                            required property int index
                            Layout.columnSpan: index === groupPages.count - 1 && index % 2 === 0 ? links.columns : 1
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
    }
}
