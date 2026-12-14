pragma ComponentBehavior: Bound
import Hyprstack
import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.extensions
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "extension"
    title: Tr.tr("Plugins")
    objectName: "pluginsPage"
    readonly property var selected: Plugins.byId(Plugins.selectedId)
    readonly property var schema: selected?.compatible ? selected.settingsSchema ?? [] : []
    Component.onCompleted: Plugins.reload()
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError {
            error: Plugins.error
        }
        SettingsCard {
            visible:Plugins.recoveryMode
            title:Tr.tr("Extension recovery mode")
            description:Tr.tr("Extensions were suspended after an unexpected shell exit. Enable them individually below to identify the problem.")
            icon:"health_and_safety"
            InfoRow {label:Tr.tr("Reason");value:Tr.tr(Plugins.recoveryReason)}
            RowButton {text:Tr.tr("Resume all configured extensions");icon:"play_arrow";onClicked:Plugins.setRecovery(false)}
        }
        SettingsCard {
            title: Tr.tr("Installed extensions")
            icon: "extension"

            badge: String(Plugins.plugins.length)
            SearchBar {
                id: extensionFilter
                objectName: "extensionFilter"
                Layout.fillWidth: true
                placeholderText: Tr.tr("Search")
                readonly property string query: text.trim().toLowerCase()
            }
            InfoRow {
                visible: !extensions.count && !Plugins.busy
                label: Tr.tr("No results")
                value: extensionFilter.text
            }
            Repeater {
                id: extensions
                model: Plugins.plugins.filter(item => !extensionFilter.query ||
                    [Plugins.title(item), item.id, Tr.tr(item.description)].join(" ").toLowerCase().includes(extensionFilter.query))
                delegate: ColumnLayout {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small
                    ToggleRow {
                        text: Plugins.title(row.modelData)
                        subtext: Tr.tr(row.modelData.description) + (row.modelData.compatible ? "" : " · " + (row.modelData.issues.some(i => i.startsWith("Missing dependency:")) ? Tr.tr("Dependencies are missing") : Tr.tr("Requires adaptation")))
                        checked: row.modelData.enabled
                        enabled: row.modelData.compatible && !Plugins.busy
                        onToggled: Plugins.setEnabled(row.modelData.id, checked)
                    }
                    RowButton {
                        objectName: "plugin-" + row.modelData.id
                        text: Tr.tr("Settings and details")
                        subtext: row.modelData.isolated ? Tr.tr("Isolated process · declarative interface") : Tr.tr("Trusted QML · full shell access")
                        icon: "tune"
                        onClicked: Plugins.selectedId = row.modelData.id
                    }
                }
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            objectName: "extensionCatalogue"
            title:Tr.tr("Extension catalogue")
            description:Tr.tr("Browse bundled extensions or load a compatible HTTPS catalogue. Installation does not enable third-party code automatically.")
            icon:"extension"
            SearchBar {
                id: catalogueSearch
                Layout.fillWidth: true
                visible: Plugins.catalogue.length > 0
                placeholderText: Tr.tr("Search")
            }
            TextFieldRow {id:catalogueSource;label:Tr.tr("Catalogue URL");subtext:Tr.tr("Optional HTTPS JSON catalogue");value:""}
            RowButton {text:Tr.tr("Load catalogue");icon:"refresh";disabled:Plugins.busy;onClicked:Plugins.loadCatalogue(catalogueSource.field.text.trim())}
            Repeater {
                model: Plugins.catalogue.filter(entry => !catalogueSearch.text.trim() ||
                    [entry.name,entry.id,entry.description].join(" ").toLowerCase().includes(catalogueSearch.text.trim().toLowerCase()))
                SettingsCard {
                    id:catalogueEntry
                    required property var modelData
                    title:modelData.name||modelData.id
                    description:modelData.description||""
                    icon:modelData.icon||"extension"
                    badge:modelData.version||""
                    Image {Layout.fillWidth:true;Layout.preferredHeight:visible?150*Tokens.scale:0;visible:source.toString().length>0;source:catalogueEntry.modelData.preview??"";asynchronous:true;fillMode:Image.PreserveAspectFit;sourceSize.width:640;sourceSize.height:300}
                    InfoRow {visible:!!catalogueEntry.modelData?.dependencies;label:Tr.tr("Dependencies");value:JSON.stringify(catalogueEntry.modelData?.dependencies??[])}
                    RowButton {text:Plugins.byId(catalogueEntry.modelData.id)?Tr.tr("Settings and details"):Tr.tr("Install");icon:"extension";disabled:Plugins.busy;onClicked:{const item=catalogueEntry.modelData;if(Plugins.byId(item.id))Plugins.selectedId=item.id;else Plugins.install(item.source);}}
                }
            }
        }
        SettingsCard {
            collapsible: true
            expanded: false
            title: Tr.tr("Install an extension")
            icon: "extension"

            TextFieldRow {
                id: sourceObject
                label: Tr.tr("Plugin source")
                subtext: Tr.tr("Folder, ZIP archive, HTTPS link or GitHub plugin folder")
                value: ""
            }
            Flow {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small
                TextButton {
                    text: Tr.tr("Install")
                    enabled: !!sourceObject.field.text.trim() && !Plugins.busy
                    onClicked: Plugins.install(sourceObject.field.text.trim())
                }
                TextButton {
                    text: Tr.tr("Update with backup")
                    enabled: !!sourceObject.field.text.trim() && !Plugins.busy
                    onClicked: Plugins.update(sourceObject.field.text.trim())
                }
                TextButton {
                    text: Tr.tr("Reload plugins")
                    enabled: !Plugins.busy
                    onClicked: Plugins.reloadCode()
                }
            }
            RowButton {
                text: "AngelOS Community"
                subtext: Tr.tr("Browse extension sources")
                icon: "open_in_new"
                onClicked: Qt.openUrlExternally("https://github.com/MixaDoDs/AngelOS-Dotfiles/tree/main/.config/quickshell/angelos/plugins")
            }
            RowButton {
                text: "Noctalia Community"
                subtext: Tr.tr("Compatibility is checked on import")
                icon: "open_in_new"
                onClicked: Qt.openUrlExternally("https://github.com/noctalia-dev/community-plugins")
            }
        }
        SettingsCard {
            title: Tr.tr("Restore removed extension")
            icon: "extension"
            visible: Plugins.removed.length > 0

            Repeater {
                model: Plugins.removed
                delegate: RowButton {
                    required property var modelData
                    text: Tr.tr(modelData.name) + " · " + modelData.version
                    icon: "restore_from_trash"
                    onClicked: Plugins.restore(modelData.id)
                }
            }
            FeatureError {
                error: Plugins.errors.join("\n")
            }
        }
        SettingsSheet {
            title: Plugins.title(root.selected)
            requested: !!root.selected
            onDismissed: Plugins.selectedId = ""
            FeatureError { error: Plugins.error ?? "" }
            ColumnLayout {
                Layout.fillWidth: true
                visible: !!root.selected
                spacing: Tokens.spacing.small
                SettingsCard {
                    objectName: "extensionAccess"
                    title: Tr.tr("Execution model")
                    icon: "shield"
                    description: root.selected?.isolated ? Tr.tr("Isolated process · declarative interface") : Tr.tr("Trusted QML · full shell access")
                    ToggleRow {
                        visible: !!root.selected?.isolated && !!root.selected?.networkRequested
                        text: Tr.tr("Allow network access")
                        subtext: Tr.tr("Restart the extension with the selected permission")
                        checked: !!root.selected?.networkGranted
                        disabled: Plugins.busy
                        onToggled: Plugins.grantNetwork(Plugins.selectedId, checked)
                    }
                }
                SettingsCard {
                    title: Tr.tr("Settings and details")
                    icon: "info"
                    badge: root.selected?.version ?? ""
                    collapsible: true
                    expanded: false
                    InfoRow {
                        label: Tr.tr("Entry points")
                        value: Object.keys(root.selected?.entryPoints ?? {}).join(", ") || "—"
                    }
                    InfoRow {
                        visible: !!root.selected?.styleIssues?.length
                        label: Tr.tr("Review fixed colours, fonts or sizes")
                        value: (root.selected?.styleIssues ?? []).join(", ")
                    }
                    InfoRow {
                        label: Tr.tr("Format")
                        value: root.selected?.format ?? ""
                    }
                    InfoRow {
                        label: Tr.tr("Author")
                        value: root.selected?.author ?? ""
                    }
                    InfoRow {
                        label: Tr.tr("License")
                        value: root.selected?.license ?? ""
                    }
                }
                FeatureError {
                    error: (root.selected?.issues ?? []).join("\n")
                }
                SettingsCard {
                    visible:!!Plugins.selectedId && (Plugins.faults[Plugins.selectedId]??[]).length>0
                    title:Tr.tr("Extension error log")
                    icon:"bug_report"
                    Repeater {
                        model:Plugins.faults[Plugins.selectedId]??[]
                        InfoRow {required property var modelData;label:new Date(modelData.time*1000).toLocaleString();value:modelData.error}
                    }
                }
                FeatureError {
                    error: Plugins.runtimeErrors[Plugins.selectedId] ?? ""
                }
                RowButton {
                    visible: root.selected?.adapter === "wallpaper-engine"
                    text: Tr.tr("Open native Wallpaper Engine integration")
                    icon: "wallpaper"
                    onClicked: {
                        root.nState.openPage("live-wallpapers");
                    }
                }
                Repeater {
                    model: root.schema
                    delegate: GenericSettingRow {
                        required property var modelData
                        spec: modelData
                        value: root.selected?.settings?.[modelData.key] ?? modelData.default
                        enabled: !Plugins.busy
                        onEdited: value => Plugins.saveSettings(Plugins.selectedId, Object.assign({}, root.selected.settings, {
                                [modelData.key]: value
                            }))
                    }
                }
                PluginSlot {
                    Layout.fillWidth: true
                    pluginId: Plugins.selectedId
                    slot: "menuComponent"
                    menuHost: QtObject { function close(): void { Plugins.selectedId=""; } }
                }
                PluginSlot {
                    Layout.fillWidth: true
                    pluginId: Plugins.selectedId
                    slot: "settings"
                }
                PluginSlot {
                    Layout.fillWidth: true
                    pluginId: Plugins.selectedId
                    slot: "panel"
                }
                Repeater {
                    model: root.selected?.enabled ? root.selected?.actions ?? [] : []
                    delegate: RowButton {
                        required property var modelData
                        text: Tr.tr(modelData.label ?? "")
                        icon: modelData.icon ?? "play_arrow"
                        onClicked: {
                            if (Array.isArray(modelData.command))
                                CUtils.execDetached(modelData.command);
                            else if (modelData.url)
                                Qt.openUrlExternally(modelData.url);
                        }
                    }
                }
                ActionGrid {
                    ConfirmRow {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        text: Tr.tr("Roll back version")
                        confirmText: text
                        icon: "restore"
                        disabled: Plugins.busy || !(root.selected?.backupCount > 0)
                        onConfirmed: Plugins.rollback(Plugins.selectedId)
                    }
                    ConfirmRow {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        text: Tr.tr("Remove extension")
                        detail: Plugins.title(root.selected)
                        confirmText: text
                        icon: "delete"
                        disabled: Plugins.busy
                        onConfirmed: Plugins.remove(Plugins.selectedId)
                    }
                }
            }
        }
    }
}
