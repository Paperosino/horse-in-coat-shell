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
        GridLayout {
            Layout.fillWidth: true
            columns: root.gridColumns
            uniformCellWidths: true
            rowSpacing: Tokens.spacing.small
            columnSpacing: Tokens.spacing.small

            Repeater {
                model: {
                    const walls = root.matches.slice();
                    while (walls.length && walls.length < root.gridColumns)
                        walls.push(null);
                    return walls;
                }

                WallItem {
                    required property FileSystemEntry modelData

                    // Empty placeholders for sizing
                    opacity: modelData ? 1 : 0
                    enabled: modelData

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
}
