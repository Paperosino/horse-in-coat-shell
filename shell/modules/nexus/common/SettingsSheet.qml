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
    onAboutToHide: {
        if (!requested) return;
        // A disappearing page is still evaluating the visible binding.
        if (parent?.visible && Controls.Overlay.overlay) dismissed();
        else Qt.callLater(resetHiddenRequest);
    }
    function resetHiddenRequest(): void {
        if (!visible && requested) dismissed();
    }
    onAboutToShow: scroll.contentY = 0
    // A cancelled first frame must not paint Shapes after overlay detachment.
    property bool finishedOpening: false
    onOpened: finishedOpening = true
    onClosed: finishedOpening = false
    anchors.centerIn: Controls.Overlay.overlay
    readonly property real unit: parent ? parent.Tokens.scale : 1
    readonly property bool tight: (Controls.Overlay.overlay?.width ?? 0) < 520 * unit || (Controls.Overlay.overlay?.height ?? 0) < 440 * unit
    padding: parent ? (tight ? parent.Tokens.padding.medium : parent.Tokens.padding.extraLarge) : 0
    enter: Transition {
        enabled: !GlobalConfig.appearance.reducedMotion
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 }
            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 230; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition {
        enabled: !GlobalConfig.appearance.reducedMotion
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 100 }
    }
    width: Math.max(1, Math.min((compact ? 480 : 760) * unit, (Controls.Overlay.overlay?.width ?? 0) - 2 * padding))
    height: Math.max(1, Math.min(frame.implicitHeight + 2 * padding, (Controls.Overlay.overlay?.height ?? 0) - 2 * padding))
    Controls.Overlay.modal: Rectangle { color: Qt.alpha(Colours.palette.m3scrim, 0.42) }
    background: StyledRect {
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainerLow
        border.width: Tokens.scale
        border.color: Colours.palette.m3outlineVariant
    }
    contentItem: Item {
        readonly property bool settingsMenuHost: true
        Tokens.screen: sheet.parent?.Tokens.screen ?? ""
        ColumnLayout {
            id: frame
            visible: sheet.requested || sheet.finishedOpening
            anchors.fill: parent
            spacing: Tokens.spacing.medium
            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: sheet.title
                    textFormat: Text.PlainText
                    font: sheet.tight ? Tokens.font.title.medium : Tokens.font.title.large
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
                IconButton {
                    icon: "close"
                    SettingsHint { message: Tr.tr("Close") + "  ·  Esc"; showing: parent.hovered && !parent.pressed }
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
