pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts
    readonly property var task: popouts.taskButton
    readonly property var windows: task?.windows ?? []

    // The popup has both an outer screen margin and an inner viewport inset.
    implicitWidth: Math.min(Math.max(1, popouts.screen.width - Tokens.padding.large * 4),
        previews.implicitWidth)
    implicitHeight: previews.implicitHeight

    readonly property bool showing: visible && popouts.hasCurrent && popouts.currentName === "tasks"
    function syncGroup(): void {
        if (!showing) return;
        strip.cancelFlick();
        strip.contentX = 0;
        dismissEmpty();
    }
    function dismissEmpty(): void {
        if (showing && !windows.length) popouts.hasCurrent = false;
    }
    onTaskChanged: Qt.callLater(syncGroup)
    onShowingChanged: if (showing) Qt.callLater(syncGroup)
    onWindowsChanged: if (!windows.length) Qt.callLater(dismissEmpty)

    function act(operation: string, window: HyprlandToplevel): void {
        if (!showing || !window || !windows.includes(window)) return;
        popouts.hasCurrent = false;
        Hypr.windowAction(operation, window);
    }

    Flickable {
        id: strip
        objectName: "panelTaskStrip"
        anchors.fill: parent
        contentWidth: previews.implicitWidth
        contentHeight: previews.implicitHeight
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        MouseArea {
            parent: strip
            anchors.fill: parent
            z: 2
            acceptedButtons: Qt.NoButton
            enabled: root.showing && strip.contentWidth > strip.width
            onWheel: event => {
                const delta = event.pixelDelta.x || event.pixelDelta.y ||
                    (event.angleDelta.x || event.angleDelta.y) / 120 * (250 * Tokens.scale + previews.spacing);
                const next = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - delta));
                event.accepted = next !== strip.contentX;
                if (event.accepted) {
                    strip.cancelFlick();
                    strip.contentX = next;
                }
            }
        }

        Row {
            id: previews
            spacing: Tokens.spacing.medium

            Repeater {
                model: ScriptModel { values: root.windows }

                delegate: Column {
                    id: card

                    required property HyprlandToplevel modelData
                    readonly property bool minimized: Hypr.isMinimized(modelData)
                    width: 250 * Tokens.scale
                    spacing: Tokens.spacing.small

                    StyledClippingRect {
                        width: 250 * Tokens.scale
                        height: 140 * Tokens.scale
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3surfaceContainerLowest
                        clip: true

                        Loader {
                            id: capture
                            objectName: "panelTaskCapture"
                            anchors.fill: parent
                            active: root.showing && !!card.modelData?.wayland && strip.width > 0
                                && card.x + card.width > strip.contentX && card.x < strip.contentX + strip.width
                            sourceComponent: ScreencopyView {
                                captureSource: card.modelData?.wayland ?? null
                                live: !card.minimized
                                constraintSize: Qt.size(250, 140)
                            }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            visible: !(capture.item as ScreencopyView)?.hasContent
                            implicitSize: 44 * Tokens.scale
                            source: Icons.getAppIcon(card.modelData?.lastIpcObject.class ?? "", "application-x-executable")
                        }
                        MaterialIcon {
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.margins: Tokens.padding.small
                            visible: card.minimized
                            text: "minimize"
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        transform: ButtonPress { input: pressTarget }
                        MouseArea {
                            id: pressTarget
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.act("activate", card.modelData)
                        }
                    }

                    StyledText {
                        width: parent.width
                        textFormat: Text.PlainText; text: card.modelData?.title ?? ""
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    Row {
                        spacing: 4 * Tokens.scale
                        WindowButton {
                            icon: card.minimized ? "open_in_full" : "minimize"
                            onClicked: root.act(card.minimized ? "restore" : "minimize", card.modelData)
                        }
                        WindowButton {
                            icon: Hypr.isMaximized(card.modelData) ? "filter_none" : "crop_square"
                            onClicked: root.act("maximize", card.modelData)
                        }
                        WindowButton {
                            icon: "close"
                            danger: true
                            onClicked: root.act("close", card.modelData)
                        }
                    }
                }
            }
        }
    }

    component WindowButton: Rectangle {
        required property string icon
        property bool danger
        signal clicked
        width: 38 * Tokens.scale
        height: 30 * Tokens.scale
        radius: Tokens.rounding.small
        color: mouse.containsMouse ? Colours.palette.m3surfaceContainerHighest : "transparent"
        Behavior on color { CAnim {} }

        MaterialIcon {
            anchors.centerIn: parent
            text: parent.icon
            color: parent.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
        }

        transform: ButtonPress { input: mouse }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }
}
