pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Hyprstack.I18n
import Quickshell
import Quickshell.Hyprland
import Hyprstack.Config
import qs.components
import qs.services

Item {
    id: root

    required property ShellScreen screen
    required property HyprlandToplevel client

    readonly property bool compact: screen.width < 900 * Tokens.scale
    implicitWidth: Math.min(screen.width - 2 * Tokens.padding.large,
        (!client || compact ? 520 : 1080) * Tokens.scale)
    implicitHeight: Math.min(screen.height * 0.82, client ? Math.max(520 * Tokens.scale,
        screen.height * Tokens.sizes.winfo.heightMult) : empty.implicitHeight + 4 * Tokens.padding.large)

    ColumnLayout {
        id: empty
        visible: !root.client
        anchors.centerIn: parent
        width: root.width - 2 * Tokens.padding.large
        spacing: Tokens.spacing.medium
        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            text: "web_asset_off"
            fontStyle: Tokens.font.icon.extraLarge
            color: Colours.palette.m3primary
        }
        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("No active client")
            font: Tokens.font.title.medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Try switching to a window")
            color: Colours.palette.m3onSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    RowLayout {
        visible: !!root.client
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        Loader {
            active: !!root.client && !root.compact
            visible: active
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 540 * Tokens.scale
            Layout.fillHeight: true
            sourceComponent: Preview { screen: root.screen; client: root.client }
        }

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.preferredWidth: 460 * Tokens.scale
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: column.implicitHeight
            onContentHeightChanged: if ((buttons.moveToWsExpanded || buttons.confirming) && !moving)
                contentY = Math.max(0, contentHeight - height)
            ScrollBar.vertical: ScrollBar {}

            ColumnLayout {
                id: column
                width: scroll.width - Tokens.spacing.small
                spacing: Tokens.spacing.medium
                StyledRect {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: Math.min(info.implicitHeight + Tokens.padding.large,
                        Math.max(scroll.height * 0.45, scroll.height - buttons.implicitHeight - column.spacing))
                    radius: Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHigh
                    Flickable {
                        anchors.fill: parent
                        anchors.margins: Tokens.spacing.small
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: width
                        contentHeight: info.implicitHeight + Tokens.spacing.small
                        clip: true
                        ScrollBar.vertical: ScrollBar {}
                        Details { id: info; width: parent.width; client: root.client }
                    }
                }
                StyledRect {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: buttons.implicitHeight
                    radius: Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHigh
                    Buttons {
                        id: buttons
                        client: root.client
                    }
                }
            }
        }
    }
}
