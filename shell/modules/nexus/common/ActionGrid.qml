pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config

// Related actions share one row only when both labels have room to wrap.
GridLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredWidth: 1
    columns: width >= 560 * Tokens.scale ? 2 : 1
    uniformCellWidths: true
    rowSpacing: Tokens.spacing.small
    columnSpacing: Tokens.spacing.small
}
