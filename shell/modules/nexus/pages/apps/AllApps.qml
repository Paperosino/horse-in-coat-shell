pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    property string query
    readonly property var applications: [...ApplicationCatalogue.applications.values].sort((a,b) => a.name.localeCompare(b.name))
    readonly property var matches: {
        const terms = query.trim().toLocaleLowerCase().split(/\s+/);
        if (!query.trim()) return applications;
        return applications.filter(app => {
            const label = [app.name, app.id, app.genericName, app.comment].join(" ").toLocaleLowerCase();
            return terms.every(term => label.includes(term));
        });
    }
    title: Tr.tr("All apps")
    isSubPage: true

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth

        SearchBar {
            objectName:"installedAppsSearch"
            Layout.fillWidth:true
            placeholderText:Tr.tr("Search applications...")
            onTextChanged:root.query=text
        }
        StyledText {
            Layout.fillWidth: true
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
            text: root.matches.length ? Tr.tr("Applications · %1").arg(root.matches.length)
                : Tr.tr("No applications found. Try another name or description.")
        }
        SettingsCatalogue {
            id: list
            objectName: "installedAppsCatalogue"
            viewport: root.flickable
            entries: root.matches
            tile: ConnectedRect {
                id: appItem

                required property var modelData
                width: list.tileWidth
                height: list.tileHeight

                transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                StateLayer {
                    id: pressArea1
                    keyboardFocusable: true
                    Accessible.role: Accessible.Button
                    Accessible.name: appItem.modelData.name
                    Accessible.description: appItem.modelData.comment || appItem.modelData.genericName || appItem.modelData.id
                    onClicked: {
                        root.nState.selectedApp = appItem.modelData;
                        root.nState.openSubPage(2);
                    }
                }

                SettingsHint {
                    showing: pressArea1.containsMouse && !pressArea1.pressed && (nameText.truncated || descriptionText.truncated)
                    message: appItem.modelData.name + "\n" + descriptionText.text
                }
                RowLayout {
                    id: appRow

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    ApplicationBadge {
                        label: appItem.modelData.name
                        icon: appItem.modelData.icon ?? ""
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            Layout.fillWidth: true
                            id: nameText
                            text: appItem.modelData.name
                            font: Tokens.font.body.medium
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: text
                            id: descriptionText
                            text: appItem.modelData.comment || appItem.modelData.genericName || appItem.modelData.id
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.body.small
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }
                    }

                    MaterialIcon {
                        visible: Strings.testRegexList(GlobalConfig.launcher.favouriteApps, appItem.modelData.id)
                        text: "favorite"
                        fill: 1
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.small
                    }

                    MaterialIcon {
                        text: "chevron_right"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                    }
                }
            }
        }
    }
}
