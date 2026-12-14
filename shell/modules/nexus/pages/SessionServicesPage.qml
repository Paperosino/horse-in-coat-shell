pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "play_circle"
    property bool autostartOnly: false
    title: autostartOnly ? Tr.tr("Autostart") : Tr.tr("User services and timers")
    objectName: "sessionServicesPage"
    Component.onCompleted: autostartOnly ? SystemControls.reloadAutostart() : SystemControls.reloadUnits()
    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError {
            error: SystemControls.error
        }
        SearchBar {
            id: query
            objectName: "serviceSearch"
            Layout.fillWidth: true
            placeholderText: root.autostartOnly ? Tr.tr("Search applications...") : Tr.tr("Filter services")
            readonly property string needle: text.trim().toLocaleLowerCase()
        }
        StyledText {
            visible: !!query.needle && !(root.autostartOnly ? startupItems.count : userUnits.count)
            Layout.fillWidth: true
            text: Tr.tr("Nothing matches this filter.")
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
        }
        ColumnLayout {
            spacing: Tokens.spacing.small
            Layout.fillWidth: true
            visible: root.autostartOnly
            SettingsForm {
                id: createEntry
                objectName: "newStartupEntry"
                title: Tr.tr("Add autostart application")
                icon: "add"
                FeatureError { error: SystemControls.error }
                Connections {
                    target: SystemControls
                    function onAutostartAdded(): void {
                        appName.clear();
                        appCommand.clear();
                        createEntry.expanded = false;
                        query.clear();
                    }
                }
                TextFieldRow {
                    id: appName
                    label: Tr.tr("Name")
                    value: ""
                }
                TextFieldRow {
                    id: appCommand
                    label: Tr.tr("Command")
                    value: ""
                }
                RowButton {
                    text: Tr.tr("Add autostart application")
                    icon: "add"
                    disabled: !appName.field.text.trim() || !appCommand.field.text.trim() || SystemControls.busy
                    onClicked: {
                        SystemControls.addAutostart(appName.field.text, appCommand.field.text);

                    }
                }
            }
            Repeater {
                id: startupItems
                model: SystemControls.autostart.filter(a => !query.needle || [a.name, a.command].join(" ").toLocaleLowerCase().includes(query.needle))
                delegate: ToggleRow {
                    required property var modelData
                    text: modelData.name
                    subtext: modelData.command
                    checked: modelData.enabled
                    enabled: !SystemControls.busy
                    onToggled: SystemControls.setAutostart(modelData.id, checked)
                }
            }

        }
        ColumnLayout {
            spacing: Tokens.spacing.small
            Layout.fillWidth: true
            visible: !root.autostartOnly
            SectionHeader {
                text: Tr.tr("User services and timers")
            }
            ToggleRow {
                id: showAll
                text: Tr.tr("Show inactive services")
                checked: false
            }
            Repeater {
                id: userUnits
                model: SystemControls.units.filter(u => (showAll.checked || u.active === "failed" || u.active === "active" || u.enabled) && (!query.needle || u.id.toLocaleLowerCase().includes(query.needle)))
                delegate: SettingsCard {
                    id: unit
                    required property var modelData
                    Layout.fillWidth: true
                    title: modelData.id
                    description: modelData.active + " · " + modelData.sub + " · " + modelData.state
                    icon: modelData.id.endsWith(".timer") ? "schedule" : "settings"
                    collapsible: true
                    expanded: modelData.active === "failed"
                    ToggleRow {
                        text: Tr.tr("Autostart")
                        checked: unit.modelData.enabled
                        enabled: !SystemControls.busy && !["static", "indirect", "masked"].includes(unit.modelData.state)
                        onToggled: SystemControls.service(checked ? "enable" : "disable", unit.modelData.id)
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small
                        TextButton {
                            text: Tr.tr("Start")
                            enabled: !SystemControls.busy
                            onClicked: SystemControls.service("start", unit.modelData.id)
                        }
                        TextButton {
                            text: Tr.tr("Stop")
                            enabled: !SystemControls.busy
                            onClicked: SystemControls.service("stop", unit.modelData.id)
                        }
                        TextButton {
                            text: Tr.tr("Restart")
                            enabled: !SystemControls.busy
                            onClicked: SystemControls.service("restart", unit.modelData.id)
                        }
                    }
                }
            }
        }
        RowButton {
            text: Tr.tr("Refresh")
            icon: "refresh"
            onClicked: root.autostartOnly ? SystemControls.reloadAutostart() : SystemControls.reloadUnits()
        }
    }
}
