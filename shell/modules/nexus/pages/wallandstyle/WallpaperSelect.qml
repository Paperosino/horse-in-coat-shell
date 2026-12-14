pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Hyprstack.Components
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Models
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Wallpapers")
    isSubPage: true
    readonly property int gridColumns: Math.max(1, Math.min(Config.nexus.wallpapersPerRow, Math.floor(cappedWidth / (160 * Tokens.scale))))

    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        SettingsHero {
            objectName: "staticWallpaper"
            visible: !root.compactHeader && !!Wallpapers.actualCurrent
            heading: Tr.tr("Current background")
            hint: String(Wallpapers.actualCurrent).split("/").pop()
            illustration: Item {
                DesktopPreview { anchors.centerIn: parent; width: Math.min(parent.width, parent.height / 0.66) }
            }
        }

        GridLayout {
            columns: root.cappedWidth < 390 * Tokens.scale ? 1 : 2
            Layout.alignment: Qt.AlignHCenter
            columnSpacing: Tokens.spacing.small
            rowSpacing: Tokens.spacing.small

            IconTextButton {
                icon: "photo_library"
                text: Tr.tr("Browse")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                onClicked: browseDialog.open()

                FileDialog {
                    id: browseDialog

                    title: Tr.tr("Select an image")
                    filterLabel: Tr.tr("Image files")
                    filters: Images.validImageExtensions
                    onAccepted: path => {
                        Wallpapers.setWallpaper(path);
                        root.nState.closeSubPage();
                    }
                }
            }

            IconTextButton {
                icon: "shuffle"
                text: Tr.tr("Random")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                type: IconTextButton.Tonal
                onClicked: {
                    Wallpapers.setRandom();
                    root.nState.closeSubPage();
                }
            }
        }

        SectionHeader { text: Tr.tr("Local wallpapers") }
        SearchBar {
            id: search
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search images and folders")
            readonly property string query: text.trim().toLocaleLowerCase()
        }

        SettingsCatalogue {
            id: localWalls
            objectName: "wallpaperCatalogue"
            viewport: root.flickable
            columns: Math.min(root.gridColumns, Math.max(2, entries.length))
            readonly property real previewHeight: Math.min(tileWidth * 0.68, 200 * Tokens.scale)
            tileHeight: previewHeight + caption.height + Tokens.spacing.small + Tokens.padding.small
            FontMetrics { id: caption; font: Tokens.font.label.builders.small.weight(Font.Medium).build() }
            entries: {
                const walls = Wallpapers.list;
                const baseDir = Paths.wallsdir;
                const categories = Object.create(null);
                const list = [];
                for (const w of walls) {
                    if (w.parentDir !== baseDir) {
                        const category = Wallpapers.getCategoryFor(w);
                        if (search.query && !category.toLocaleLowerCase().includes(search.query)) continue;
                        if (category && (!(category in categories) || categories[category].name.localeCompare(w.name) > 0))
                            categories[category] = w;
                    } else {
                        if (w.name.toLocaleLowerCase().includes(search.query)) list.push(w);
                    }
                }
                list.push(...Object.values(categories));
                list.sort((a, b) => ((a.parentDir === baseDir) - (b.parentDir === baseDir)) || a.name.localeCompare(b.name));
                return list;
            }
            tile: WallItem {
                required property FileSystemEntry modelData
                width: localWalls.tileWidth
                height: localWalls.tileHeight
                imgHeight: localWalls.previewHeight
                folder: modelData.parentDir !== Paths.wallsdir
                current: !folder && String(modelData.path) === String(Wallpapers.actualCurrent)
                source: String(modelData?.path ?? "")
                text: {
                    if (modelData.parentDir !== Paths.wallsdir) {
                        const category = Wallpapers.getCategoryFor(modelData);
                        return category.slice(0, 1).toUpperCase() + category.slice(1);
                    }
                    return modelData.name;
                }
                onClicked: {
                    if (modelData.parentDir !== Paths.wallsdir) {
                        root.nState.selectedWallpaperCategory = Wallpapers.getCategoryFor(modelData);
                        root.nState.openSubPage(2); // Category page
                    } else {
                        Wallpapers.setWallpaper(modelData.path);
                        root.nState.closeSubPage();
                    }
                }
            }
        }

        Loader {
            Layout.fillWidth: true

            asynchronous: true
            active: localWalls.entries.length === 0
            visible: active

            sourceComponent: StyledRect {
                color: Colours.tPalette.m3surfaceContainer
                radius: Tokens.rounding.extraLarge
                implicitHeight: noWallsLayout.implicitHeight + Tokens.padding.extraExtraLarge * 2

                ColumnLayout {
                    id: noWallsLayout

                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 2 * Tokens.padding.large)
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "hide_image"
                        color: Colours.palette.m3outline
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: search.query ? Tr.tr("No matching images or folders") : Tr.tr("No local wallpapers found")
                        color: Colours.palette.m3outline
                        font: Tokens.font.title.small
                    }
                }
            }
        }
    }
}
