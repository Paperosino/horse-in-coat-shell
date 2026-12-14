import Hyprstack.Config
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

StyledText {
    id: header
    property bool first

    Layout.fillWidth: true
    Layout.topMargin: parent instanceof SettingsColumn ? (parent as SettingsColumn).beforeSection(header) : first ? 0 : Tokens.spacing.small
    color: Colours.palette.m3onSurface
    font: Tokens.font.title.medium
    Layout.minimumWidth: 0
    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
}
