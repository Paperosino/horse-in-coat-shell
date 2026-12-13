pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.services

// The popup belongs to the invoking row, but only the window overlay lays it out.
Controls.Popup {
    id: sheet
    required property string title
    required property bool requested
    property bool compact: false
    default property alias entries: fields.data
    readonly property alias body: fields
    property Item footer
    signal dismissed()
    function reveal(item: Item): void {
        const pos = item.mapToItem(fields, 0, 0);
        scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height, pos.y - (scroll.height - item.height) / 2));
    }

    modal: true
    focus: true
    dim: true
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    visible: requested && !!parent?.visible && !!Controls.Overlay.overlay
    onClosed: if (requested) dismissed()
    onAboutToShow: scroll.contentY = 0
    anchors.centerIn: Controls.Overlay.overlay
    padding: parent ? parent.Tokens.padding.large : 0
    width: Math.max(1, Math.min((compact ? 440 : 680) * (parent ? parent.Tokens.scale : 1), (Controls.Overlay.overlay?.width ?? 0) - 2 * padding))
    height: Math.max(1, Math.min(frame.implicitHeight + 2 * padding, (Controls.Overlay.overlay?.height ?? 0) - 2 * padding))
    Controls.Overlay.modal: Rectangle { color: Qt.alpha(Colours.palette.m3scrim, 0.42) }
    background: StyledRect {
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerHigh
        border.width: Tokens.scale
        border.color: Colours.palette.m3outlineVariant
    }
    contentItem: Item {
        readonly property bool settingsMenuHost: true
        Tokens.screen: sheet.parent?.Tokens.screen ?? ""
        ColumnLayout {
            id: frame
            anchors.fill: parent
            spacing: Tokens.spacing.medium
            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: sheet.title
                    textFormat: Text.PlainText
                    font: Tokens.font.title.medium
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                IconButton {
                    icon: "close"
                    Accessible.name: Tr.tr("Close")
                    onClicked: sheet.close()
                }
            }
            Flickable {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 0
                implicitHeight: fields.implicitHeight
                contentHeight: fields.implicitHeight
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                ColumnLayout {
                    id: fields
                    width: Math.max(0, scroll.width - Tokens.spacing.small)
                    spacing: Tokens.spacing.small
                }
            }
            Item {
                visible: !!sheet.footer
                Layout.fillWidth: true
                implicitHeight: sheet.footer?.implicitHeight ?? 0
                children: sheet.footer ? [sheet.footer] : []
            }
            RowButton {
                visible: sheet.compact
                text: Tr.tr("Cancel")
                icon: "close"
                onClicked: sheet.close()
            }
        }
    }
}
