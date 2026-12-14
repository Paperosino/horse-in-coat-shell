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

    title: Tr.tr("Add layout")
    isSubPage: true

    property string query

    readonly property var available: KeyboardConf.layouts.filter(layout => !KeyboardConf.layoutCodes.includes(layout.code))
    readonly property var filtered: root.available.filter(layout => {
        const q = root.query.trim().toLowerCase();
        return q.length === 0 || layout.name.toLowerCase().includes(q) || layout.code.toLowerCase().includes(q);
    })

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        SettingsHero {
            objectName: "layoutKeys"
            visible: !root.compactHeader && !root.query && KeyboardConf.layoutCodes.length > 0
            heading: Tr.tr("Keyboard layouts")
            hint: Tr.tr("Choose another layout below. You can also search by its code.")
            illustration: Item {
                Row {
                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall
                    Repeater {
                        model: KeyboardConf.layoutCodes.slice(0,4)
                        Rectangle {
                            id: keycap
                            required property string modelData
                            required property int index
                            width: 41 * Tokens.scale
                            height: width
                            radius: Tokens.rounding.medium
                            color: index % 2 ? Colours.palette.m3tertiaryContainer : Colours.palette.m3surfaceContainerHigh
                            StyledText {
                                anchors.centerIn: parent
                                text: keycap.modelData.toUpperCase()
                                font: Tokens.font.label.medium
                                color: keycap.index % 2 ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurface
                            }
                        }
                    }
                }
            }
        }

        SearchBar {
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search layouts")
            onTextChanged: root.query = text
        }

        SettingsCatalogue {
            id: layouts
            objectName: "layoutCatalogue"
            viewport: root.flickable
            entries: root.filtered
            tile: RowButton {
                required property var modelData
                width: layouts.tileWidth
                height: layouts.tileHeight
                text: modelData.name
                subtext: modelData.code.toUpperCase()
                label.maximumLineCount: 1
                label.elide: Text.ElideRight
                trailingIcon: "add"
                onClicked: {
                    KeyboardConf.addLayout(modelData.code);
                    root.nState.closeSubPage();
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.filtered.length === 0
            text: root.available.length === 0 ? Tr.tr("All layouts are already added") : Tr.tr("No matching layouts")
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
