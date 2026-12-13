pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    title: Tr.tr("Launcher")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        // General
        SettingsCard {
            title: Tr.tr("General")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.trCtx("Enabled", "toggle label")
                checked: Config.launcher.enabled
                onToggled: GlobalConfig.launcher.enabled = checked
            }

            ToggleRow {
                text: Tr.tr("Show on hover")
                subtext: Tr.tr("Reveal when the cursor reaches the screen edge")
                checked: Config.launcher.showOnHover
                onToggled: GlobalConfig.launcher.showOnHover = checked
            }

            TextFieldRow {
                id: prefixRow

                last: true
                label: Tr.tr("Action prefix")
                subtext: Tr.tr("Prefix used to run actions in the launcher")
                errorText: Tr.tr("Prefix must not be alphanumeric")
                value: GlobalConfig.launcher.actionPrefix === ">" ? "" : GlobalConfig.launcher.actionPrefix // TODO: replace with empty only when not loaded once loaded state is exposed
                placeholderText: ">"
                maximumLength: 1
                smallField: true
                validate: /^[^a-zA-Z0-9\s]$/
                onEditingFinished: value => {
                    if (!field.valid)
                        return;
                    /// TODO: replace with GlobalConfig.launcher.resetOption("actionPrefix") on empty commit when reset is fixed
                    GlobalConfig.launcher.actionPrefix = value || ">";
                    if (GlobalConfig.launcher.actionPrefix === ">")
                        clear();
                }
            }

            // Display
        }
        SettingsCard {
            title: Tr.tr("Display")
            icon: "tune"

            GenericSettingRow {
                spec: ({label:"Application layout",type:"choice",value:LauncherPrefs.layout,choices:[
                    {value:"minimal",label:"Minimal"}, {value:"grid",label:"Grid"},
                    {value:"tiles",label:"Tiles"}, {value:"list",label:"List"}]})
                onEdited: value=>LauncherPrefs.set("layout",value)
            }
            StepperRow {
                visible: LauncherPrefs.layout==="grid"
                label: Tr.tr("Grid columns")
                from: 2
                to: 10
                stepSize: 1
                value: LauncherPrefs.columns
                onMoved: value=>LauncherPrefs.set("columns",value)
            }
            StepperRow {
                visible: LauncherPrefs.layout!=="minimal"
                label: Tr.tr("Icon size")
                from: 28
                to: 72
                stepSize: 4
                value: LauncherPrefs.size
                onMoved: value=>LauncherPrefs.set("iconSize",value)
            }
            ToggleRow {
                visible: LauncherPrefs.layout==="grid"
                text: Tr.tr("Show application names")
                checked: LauncherPrefs.labels
                onToggled: LauncherPrefs.set("labels",checked)
            }
            ToggleRow {
                text: Tr.tr("Start with favourites")
                checked: LauncherPrefs.favoritesFirst
                onToggled: LauncherPrefs.set("favoritesFirst",checked)
            }
            ToggleRow {
                text: Tr.tr("Suggest indexed files")
                subtext: Tr.tr("Search selected folders after three characters")
                checked: LauncherPrefs.suggestFiles
                onToggled: LauncherPrefs.set("suggestFiles",checked)
            }
            ToggleRow {
                text: Tr.tr("Recognise calculations automatically")
                checked: LauncherPrefs.autoCalc
                onToggled: LauncherPrefs.set("autoCalc",checked)
            }
            StepperRow {
                label: Tr.tr("Max items shown")
                value: Config.launcher.maxShown
                from: 1
                to: 20
                stepSize: 1
                onMoved: v => GlobalConfig.launcher.maxShown = v
            }

            StepperRow {
                label: Tr.tr("Max wallpapers")
                value: Config.launcher.maxWallpapers
                from: 1
                to: 30
                stepSize: 1
                onMoved: v => GlobalConfig.launcher.maxWallpapers = v
            }

            StepperRow {
                last: true
                label: Tr.tr("Drag threshold")
                subtext: Tr.tr("Pixels dragged before the launcher opens")
                value: Config.launcher.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => GlobalConfig.launcher.dragThreshold = v
            }

            // Behaviour
        }
        SettingsCard {
            title: Tr.tr("Behaviour")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.tr("Vim keybinds")
                subtext: Tr.tr("Navigate results with Ctrl+hjkl")
                checked: GlobalConfig.launcher.vimKeybinds
                onToggled: GlobalConfig.launcher.vimKeybinds = checked
            }

            ToggleRow {
                last: true
                text: Tr.tr("Enable dangerous actions")
                subtext: Tr.tr("Allow actions that shut down or log out")
                checked: GlobalConfig.launcher.enableDangerousActions
                onToggled: GlobalConfig.launcher.enableDangerousActions = checked
            }

            // Fuzzy search
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Fuzzy search")
            icon: "tune"

            ToggleRow {
                first: true
                text: Tr.tr("Apps")
                checked: GlobalConfig.launcher.useFuzzy.apps
                onToggled: GlobalConfig.launcher.useFuzzy.apps = checked
            }

            ToggleRow {
                text: Tr.tr("Actions")
                checked: GlobalConfig.launcher.useFuzzy.actions
                onToggled: GlobalConfig.launcher.useFuzzy.actions = checked
            }

            ToggleRow {
                text: Tr.tr("Schemes")
                checked: GlobalConfig.launcher.useFuzzy.schemes
                onToggled: GlobalConfig.launcher.useFuzzy.schemes = checked
            }

            ToggleRow {
                text: Tr.tr("Variants")
                checked: GlobalConfig.launcher.useFuzzy.variants
                onToggled: GlobalConfig.launcher.useFuzzy.variants = checked
            }

            ToggleRow {
                last: true
                text: Tr.tr("Wallpapers")
                checked: GlobalConfig.launcher.useFuzzy.wallpapers
                onToggled: GlobalConfig.launcher.useFuzzy.wallpapers = checked
            }
        }
    }
}
