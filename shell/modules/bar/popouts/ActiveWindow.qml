pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts
    readonly property var client: Hypr.activeToplevelFor(popouts.screen)

    readonly property real previewSize: Math.max(1, Math.min(Tokens.sizes.bar.windowPreviewSize,
        popouts.screen.width - 4 * Tokens.padding.large, popouts.screen.height * .55))
    implicitWidth: client ? child.implicitWidth : 0
    implicitHeight: child.implicitHeight

    Column {
        id: child

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            id: detailsRow

            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Tokens.spacing.medium

            IconImage {
                id: icon

                asynchronous: true
                Layout.alignment: Qt.AlignVCenter
                implicitSize: details.implicitHeight
                source: Icons.getAppIcon(root.client?.lastIpcObject.class ?? "", "image-missing")
            }

            ColumnLayout {
                id: details

                spacing: 0
                Layout.fillWidth: true

                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText; text: root.client?.title?.trim() || root.client?.lastIpcObject?.class || ""
                    font: Tokens.font.body.medium
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: !!root.client?.title?.trim() && !!text
                    text: root.client?.lastIpcObject?.class ?? ""
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            Item {
                implicitWidth: expandIcon.implicitHeight + Tokens.padding.small
                implicitHeight: expandIcon.implicitHeight + Tokens.padding.small

                Layout.alignment: Qt.AlignVCenter

                transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                StateLayer {
                    id: pressArea1
                    radius: Tokens.rounding.large
                    onClicked: root.popouts.detachRequested("winfo")
                }

                MaterialIcon {
                    id: expandIcon

                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: font.pointSize * 0.05

                    text: "chevron_right"

                    fontStyle: Tokens.font.icon.large
                }
            }
        }

        StyledClippingRect {
            width: root.previewSize
            height: root.previewSize * .625
            color: Colours.palette.m3surfaceContainerLowest
            radius: Tokens.rounding.medium

            PreviewLoader {
                id: preview
                objectName: "panelActiveCapture"
                anchors.centerIn: parent
                requested: root.visible && root.popouts.hasCurrent && root.popouts.currentName === "activewindow"
                    && !Presentation.privateOn(root.popouts.screen) && !!root.client?.wayland
                sourceComponent: ScreencopyView {
                    captureSource: root.client?.wayland ?? null
                    live: true
                    constraintSize: Qt.size(root.previewSize, root.previewSize * .625)
                }
            }

            IconImage {
                anchors.centerIn: parent
                visible: !preview.readyFrame
                implicitSize: Math.min(48 * Tokens.scale, parent.height)
                source: icon.source
            }
        }
    }
}
