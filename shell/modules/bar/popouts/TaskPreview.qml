pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts
    readonly property var task: popouts.taskButton
    readonly property var windows: task?.windows ?? []

    // The popup has both an outer screen margin and an inner viewport inset.
    readonly property real availableWidth: Math.max(1, popouts.screen.width - Tokens.padding.large * 4)
    readonly property real cardWidth: Math.min(250 * Tokens.scale, availableWidth)
    implicitWidth: Math.min(availableWidth, previews.implicitWidth)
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
                    (event.angleDelta.x || event.angleDelta.y) / 120 * (root.cardWidth + previews.spacing);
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
                    required property int index
                    readonly property bool inViewport: root.showing && strip.width > 0
                        && x + width > strip.contentX && x < strip.contentX + strip.width
                    readonly property bool minimized: Hypr.isMinimized(modelData)
                    width: root.cardWidth
                    spacing: Tokens.spacing.small

                    StyledClippingRect {
                        width: root.cardWidth
                        height: width * 140 / 250
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3surfaceContainerLowest
                        clip: true

                        PreviewLoader {
                            id: capture
                            objectName: "panelTaskCapture"
                            anchors.fill: parent
                            requested: card.inViewport && !!card.modelData?.wayland
                            sourceComponent: ScreencopyView {
                                captureSource: card.modelData?.wayland ?? null
                                live: !card.minimized
                                constraintSize: Qt.size(250, 140)
                            }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            visible: card.inViewport && !capture.readyFrame
                            implicitSize: 44 * Tokens.scale
                            source: visible ? Icons.getAppIcon(card.modelData?.lastIpcObject.class ?? "", "application-x-executable") : ""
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
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: event => root.act(event.button === Qt.MiddleButton ? "close" : "activate", card.modelData)
                        }
                    }

                    StyledText {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: card.modelData?.title.trim() || Tr.tr("Window %1").arg(card.index + 1)
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    WindowActions {
                        window: card.modelData
                        onRequested: operation => root.act(operation, card.modelData)
                    }
                }
            }
        }
    }
}
