pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.utils
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services

Item {
    id: root

    required property ShellScreen screen
    required property HyprlandToplevel client

    StyledClippingRect {
        id: preview

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: label.top
        anchors.topMargin: Tokens.padding.large
        anchors.bottomMargin: Tokens.spacing.medium

        width: parent.width

        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.medium

        PreviewLoader {
            id: capture
            objectName: "inspectorCapture"
            anchors.centerIn: parent
            requested: root.visible && !Presentation.privateOn(root.screen) && !!root.client?.wayland
                && preview.width > 0 && preview.height > 0
            sourceComponent: ScreencopyView {
                captureSource: root.client?.wayland ?? null
                live: !Hypr.isMinimized(root.client)
                constraintSize: Qt.size(preview.width, preview.height)
            }
        }

        IconImage {
            anchors.centerIn: parent
            visible: !capture.readyFrame && !!root.client && !Presentation.privateOn(root.screen)
            implicitSize: Math.min(64 * Tokens.scale, preview.width, preview.height)
            source: visible ? Icons.getAppIcon(root.client?.lastIpcObject.class ?? "", "application-x-executable") : ""
        }
    }

    StyledText {
        id: label

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.padding.large

        width: parent.width
        elide: Text.ElideRight
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        animate: true
        text: {
            const client = root.client;
            if (!client || Presentation.privateOn(root.screen))
                return Tr.tr("No active client");

            const mon = client.monitor;
            const title = client.title.trim() || client.lastIpcObject.class || Tr.tr("Window %1").arg(1);
            const position = client.lastIpcObject.at;
            if (!position || position.length < 2) return title;
            // TRANSLATORS: %1 = window title, %2 = monitor name, %3/%4 = x/y position in pixels
            return Tr.tr("%1 on monitor %2 at %3, %4").arg(title).arg(mon?.name ?? root.screen.name).arg(position[0]).arg(position[1]);
        }
    }
}
