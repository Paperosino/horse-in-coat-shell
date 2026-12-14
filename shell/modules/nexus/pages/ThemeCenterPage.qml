pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "palette"
    title: Tr.tr("Themes & automation")
    objectName: "themeCenterPage"
    readonly property FileDialog importDialog: FileDialog {
        title: Tr.tr("Import a colour scheme")
        filterLabel: Tr.tr("Colour schemes")
        filters: ["json", "txt"]
        onAccepted: path => ThemeSchemes.importFile(Paths.toLocalFile(path), Colours.currentLight ? "light" : "dark")
    }
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError {
            error: ThemeSchemes.error
        }
        PaletteHero {
            objectName: "themeSchedule"
            visible: !root.compactHeader
            hint: ThemeAutomation.enabled ? Tr.tr("Light") + "  " + String(ThemeAutomation.lightHour).padStart(2,"0")
                + ":00    ·    " + Tr.tr("Dark") + "  " + String(ThemeAutomation.darkHour).padStart(2,"0") + ":00"
                : (Colours.currentLight ? Tr.tr("Light") : Tr.tr("Dark"))
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Theme schedule")
            icon: "schedule"

            ToggleRow {
                text: Tr.tr("Switch themes by time")
                checked: ThemeAutomation.enabled
                onToggled: ThemeAutomation.save({
                    enabled: checked
                })
            }
            StepperRow {
                label: Tr.tr("Light theme from hour")
                from: 0
                to: 23
                value: ThemeAutomation.lightHour
                onMoved: v => ThemeAutomation.save({
                        lightHour: v
                    })
            }
            StepperRow {
                label: Tr.tr("Dark theme from hour")
                from: 0
                to: 23
                value: ThemeAutomation.darkHour
                onMoved: v => ThemeAutomation.save({
                        darkHour: v
                    })
            }
            GenericSettingRow {
                spec: ({
                        label: "Day theme",
                        type: "choice",
                        choices: [
                            {
                                label: Tr.tr("Current scheme"),
                                value: ""
                            },
                            ...ThemeSchemes.themes.filter(t => t.variants.some(v => v.mode === "light")).map(t => ({
                                        label: t.name,
                                        value: t.id
                                    }))]
                    })
                value: ThemeAutomation.dayTheme
                onEdited: v => ThemeAutomation.save({
                        dayTheme: v
                    })
            }
            GenericSettingRow {
                spec: ({
                        label: "Night theme",
                        type: "choice",
                        choices: [
                            {
                                label: Tr.tr("Current scheme"),
                                value: ""
                            },
                            ...ThemeSchemes.themes.filter(t => t.variants.some(v => v.mode === "dark")).map(t => ({
                                        label: t.name,
                                        value: t.id
                                    }))]
                    })
                value: ThemeAutomation.nightTheme
                onEdited: v => ThemeAutomation.save({
                        nightTheme: v
                    })
            }
        }
        SettingsCard {
            title: Tr.tr("Installed themes")
            icon: "palette"

            Repeater {
                model: ThemeSchemes.themes
                delegate: ColumnLayout {
                    id: theme
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small
                    InfoRow {
                        label: theme.modelData.name
                        value: theme.modelData.custom ? Tr.tr("Imported") : Tr.tr("Built in")
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        Repeater {
                            model: theme.modelData.variants.filter(v => v.accent === "default")
                            delegate: TextButton {
                                required property var modelData
                                text: modelData.mode === "dark" ? Tr.tr("Dark") : Tr.tr("Light")
                                enabled: !ThemeSchemes.busy
                                onClicked: ThemeSchemes.apply(theme.modelData.id, modelData.mode)
                            }
                        }
                    }
                }
            }
        }
        RowButton {
            text: Tr.tr("Import a colour scheme")
            subtext: Tr.tr("Hyprstack, Noctalia JSON or a three-color palette")
            icon: "file_open"
            onClicked: root.importDialog.open()
        }

    }
}
