pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import Hyprstack.Models
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: {
        const c = nState.selectedWallpaperCategory;
        return c.slice(0, 1).toUpperCase() + c.slice(1);
    }
    isSubPage: true
    readonly property int gridColumns: Math.max(1, Math.min(Config.nexus.wallpapersPerRow, Math.floor(cappedWidth / (160 * Tokens.scale))))

    readonly property var matches: Wallpapers.list.filter(w => Wallpapers.getCategoryFor(w) === nState.selectedWallpaperCategory
        && w.name.toLocaleLowerCase().includes(search.query)).sort((a,b) => a.name.localeCompare(b.name))
    SettingsColumn {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        SearchBar {
            id: search
            Layout.fillWidth: true
            placeholderText: Tr.tr("Search this folder")
            readonly property string query: text.trim().toLocaleLowerCase()
        }
        StyledText {
            Layout.fillWidth: true
            visible: !root.matches.length
            text: search.query ? Tr.tr("No matching images or folders") : Tr.tr("No local wallpapers found")
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
        }
        SettingsCatalogue {
            id: localWalls
            objectName: "wallpaperCatalogue"
            viewport: root.flickable
            columns: Math.min(root.gridColumns, Math.max(2, entries.length))
            readonly property real previewHeight: Math.min(tileWidth * 0.68, 200 * Tokens.scale)
            tileHeight: previewHeight + caption.height + Tokens.spacing.small + Tokens.padding.small
            FontMetrics { id: caption; font: Tokens.font.label.builders.small.weight(Font.Medium).build() }
            entries: root.matches
            tile: WallItem {
                required property FileSystemEntry modelData
                width: localWalls.tileWidth
                height: localWalls.tileHeight
                imgHeight: localWalls.previewHeight
                folder: false
                current: !folder && String(modelData.path) === String(Wallpapers.actualCurrent)
                source: String(modelData?.path ?? "")
                text: modelData?.name ?? ""
                onClicked: {
                    Wallpapers.setWallpaper(modelData.path);
                    root.nState.closeSubPage();
                    root.nState.closeSubPage();
                }
            }
        }
    }
}
