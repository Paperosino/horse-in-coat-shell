pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Hyprstack.Config
import qs.components
import qs.services

Item {
    id: preview
    property list<string> symbols: []
    property string caption
    property bool compact: false
    property bool background: true
    property bool monochrome: false
    property bool stacked: false
    property bool enabledSample: true
    StyledRect {
        anchors.centerIn: parent
        width: Math.min(parent.width, row.implicitWidth + Tokens.padding.large * 2)
        height: row.implicitHeight + Tokens.padding.medium * 2
        radius: preview.stacked ? Tokens.rounding.large : height / 2
        color: preview.background ? Colours.palette.m3surfaceContainerHigh : "transparent"
        opacity: preview.enabledSample ? 1 : 0.55
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: preview.compact ? 2 * Tokens.scale : Tokens.spacing.medium
            Repeater {
                model: preview.symbols
                StyledRect {
                    id: mark
                    required property int index
                    required property string modelData
                    implicitWidth: Math.min(32 * Tokens.scale, (preview.width - 2 * preview.Tokens.padding.large) / Math.max(1, preview.symbols.length) - row.spacing)
                    implicitHeight: implicitWidth
                    radius: index % 2 ? width * 0.32 : width / 2
                    color: preview.monochrome ? "transparent" : index % 2 ? Colours.palette.m3tertiaryContainer : Colours.palette.m3primaryContainer
                    MaterialIcon {
                        anchors.centerIn: parent
                        text: mark.modelData
                        color: preview.monochrome ? Colours.palette.m3onSurface : mark.index % 2 ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onPrimaryContainer
                        fontStyle: Tokens.font.icon.medium
                    }
                }
            }
            StyledText {
                visible: !!text
                text: preview.caption
                textFormat: Text.PlainText
                font: Tokens.font.label.medium
                color: preview.background ? Colours.palette.m3onSurface : Colours.palette.m3onSecondaryContainer
                Layout.maximumWidth: Math.max(0, preview.width - Tokens.padding.large * 2 - preview.symbols.length * (32 * Tokens.scale + row.spacing))
                elide: Text.ElideRight
                maximumLineCount: 2
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
