pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config

GridLayout {
    property int maximumColumns: 2
    property real minimumCell: 144 * Tokens.scale
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    uniformCellWidths: true
    uniformCellHeights: true
    columnSpacing: Tokens.spacing.small
    rowSpacing: Tokens.spacing.small
    columns: {
        const capacity = Math.floor((width + columnSpacing) / (minimumCell + columnSpacing));
        if (maximumColumns === 6 && capacity < 6) return capacity >= 3 ? 3 : Math.max(1, capacity);
        return Math.max(1, Math.min(maximumColumns, capacity));
    }
}
