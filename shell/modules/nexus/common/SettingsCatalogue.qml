pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config

// Keep PageBase as the only scrolling surface. A recycled grid follows its
// viewport, so a long catalogue doesn't instantiate every icon at once.
Item {
    id: root
    required property Flickable viewport
    required property var entries
    required property Component tile
    property int columns: width >= 720 * Tokens.scale ? 2 : 1
    readonly property real gap: Tokens.spacing.small
    readonly property int tileWidth: Math.floor((width + gap) / columns - gap)
    property real tileHeight: Math.ceil(Math.max(72 * Tokens.scale,
        titleMetrics.height + detailMetrics.height + Tokens.spacing.extraSmall + Tokens.padding.medium * 2))
    readonly property alias grid: results
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: entries.length > 0
    implicitHeight: Math.max(0, Math.ceil(entries.length / columns) * (tileHeight + gap) - gap)
    FontMetrics { id: titleMetrics; font: Tokens.font.body.medium }
    FontMetrics { id: detailMetrics; font: Tokens.font.body.small }
    GridView {
        id: results
        readonly property real offset: Math.max(0, Math.min(root.height - height,
            root.viewport.contentY - root.mapToItem(root.viewport.contentItem, 0, 0).y))
        width: root.width + root.gap
        height: Math.min(root.height, root.viewport.height)
        cellWidth: width / root.columns
        cellHeight: root.tileHeight + root.gap
        y: offset
        contentY: offset
        interactive: false
        clip: true
        keyNavigationEnabled: false
        currentIndex: -1
        cacheBuffer: Math.ceil(2 * cellHeight)
        reuseItems: true
        // Wait for the page layout before GridView estimates how many tiles fit.
        property bool ready: false
        FrameAnimation {
            running: !results.ready && root.visible && root.tileWidth > 0 && results.height > 0
            onTriggered: results.ready = true
        }
        model: ready && root.tileWidth > 0 && height > 0 ? root.entries : null
        delegate: root.tile
    }
}
