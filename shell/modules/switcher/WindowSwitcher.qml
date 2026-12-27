pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.misc
import qs.services
import qs.utils

Scope {
    CustomShortcut { name: "switcherNext"; description: "Next window"; onPressed: WindowSwitcher.step(1) }
    CustomShortcut { name: "switcherPrev"; description: "Previous window"; onPressed: WindowSwitcher.step(-1) }
    CustomShortcut {
        name: "switcherAccept"
        description: "Activate selected window"
        onPressed: WindowSwitcher.accept(false)
        // The compositor's global dispatcher retains the originating key's
        // state: releasing Alt emits released, whereas Enter emits pressed.
        onReleased: WindowSwitcher.accept(false)
    }
    CustomShortcut { name: "switcherUp"; description: "Previous window row"; onPressed: WindowSwitcher.moveRow(-1, popup.columns) }
    CustomShortcut { name: "switcherDown"; description: "Next window row"; onPressed: WindowSwitcher.moveRow(1, popup.columns) }
    CustomShortcut { name: "switcherPageUp"; description: "Previous window page"; onPressed: popup.movePage(-1) }
    CustomShortcut { name: "switcherPageDown"; description: "Next window page"; onPressed: popup.movePage(1) }
    CustomShortcut { name: "switcherFirst"; description: "First window"; onPressed: if (WindowSwitcher.opened) WindowSwitcher.select(0) }
    CustomShortcut { name: "switcherLast"; description: "Last window"; onPressed: if (WindowSwitcher.opened) WindowSwitcher.select(WindowSwitcher.windows.length - 1) }
    CustomShortcut { name: "switcherCancel"; description: "Cancel window switching"; onPressed: WindowSwitcher.close(false) }

    CustomShortcut {
        name: "switcherCloseWindow"
        description: "Close selected window"
        onPressed: {
            // Never close an off-screen keyboard selection while browsing with the mouse.
            const card = cards.itemAt(WindowSwitcher.index);
            if (card && card.y + card.height > scroller.contentY && card.y < scroller.contentY + scroller.height)
                popup.requestClose(WindowSwitcher.selected);
        }
    }

    StyledWindow {
        id: popup
        name: "window-switcher"
        readonly property bool privateScreen: Presentation.privateOn(screen)
        screen: WindowSwitcher.screen ?? Screens.screens[0]
        visible: WindowSwitcher.opened && Hypr.stacking
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        function requestClose(client: var): void {
            if (!visible || privateScreen || !WindowSwitcher.opened || !client?.lastIpcObject?.mapped
                    || !WindowSwitcher.windows.includes(client)) return;
            Hypr.windowAction("close", client);
        }

        Timer { id: handoff; interval: 400 }
        onVisibleChanged: {
            if (visible) handoff.restart();
            else handoff.stop();
        }

        readonly property int columns: Math.max(1, Math.min(4, WindowSwitcher.windows.length,
            Math.floor((screen.width - 80 * Tokens.scale) / (232 * Tokens.scale))))
        onColumnsChanged: WindowSwitcher.preferredColumn = -1
        readonly property real cardHeight: 166 * Tokens.scale
        function movePage(direction: int): void {
            if (!WindowSwitcher.opened) return;
            // On a single row there is no vertical neighbour. Page keys
            // still reach both ends, just like Home and End.
            if (WindowSwitcher.windows.length <= columns) {
                WindowSwitcher.select(direction < 0 ? 0 : WindowSwitcher.windows.length - 1);
                return;
            }
            const rows = Math.max(1, Math.floor((scroller.height + grid.rowSpacing) / (cardHeight + grid.rowSpacing)));
            WindowSwitcher.moveRow(direction * rows, columns, false);
        }
        readonly property real cardWidth: Math.max(1, Math.min(220 * Tokens.scale, screen.width - 64 * Tokens.scale))
        implicitWidth: grid.columns * cardWidth + (grid.columns - 1) * grid.columnSpacing + 40 * Tokens.scale
        implicitHeight: Math.min(screen.height * .75, grid.implicitHeight + heading.implicitHeight + 52 * Tokens.scale)

        StyledRect {
            anchors.fill: parent
            color: Colours.palette.m3surfaceContainer
            radius: Tokens.rounding.large


            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20 * Tokens.scale
                spacing: 12 * Tokens.scale

                RowLayout {
                    id: heading
                    Layout.fillWidth: true
                    MaterialIcon { text: "view_carousel"; color: Colours.palette.m3primary }
                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Switch windows")
                        elide: Text.ElideRight
                        font: Tokens.font.title.medium
                        layer.enabled: popup.visible
                    }
                    StyledText {
                        visible: !popup.privateScreen && heading.width > 480 * Tokens.scale
                        Layout.maximumWidth: heading.width * .48
                        elide: Text.ElideRight
                        text: "Alt+Del  ·  " + Tr.tr("Close window")
                        font: Tokens.font.label.medium
                        color: Colours.palette.m3onSurfaceVariant
                    }
                    StyledText {
                        text: (WindowSwitcher.index + 1) + " / " + WindowSwitcher.windows.length
                        font: Tokens.font.label.large
                        color: Colours.palette.m3primary
                    }
                }

                Flickable {
                    id: scroller
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: grid.implicitHeight
                    clip: true
                    contentWidth: width
                    contentHeight: grid.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    // A row can move when another client closes. Keep the viewport
                    // under the pointer until the user navigates with the keyboard.
                    property bool browsing: false
                    onMovementStarted: browsing = true
                    function reveal(): void {
                        if (browsing || !popup.visible || height <= 0) return;
                        const card = cards.itemAt(WindowSwitcher.index);
                        if (!card) return;
                        cancelFlick();
                        if (card.y < contentY || card.height > height) contentY = card.y;
                        else if (card.y + card.height > contentY + height)
                            contentY = card.y + card.height - height;
                    }
                    onHeightChanged: Qt.callLater(reveal)
                    Connections {
                        target: WindowSwitcher
                        function onNavigated(): void {
                            scroller.browsing = false;
                            Qt.callLater(scroller.reveal);
                        }
                    }

                    GridLayout {
                        id: grid
                        columns: popup.columns
                        columnSpacing: 12 * Tokens.scale
                        rowSpacing: 12 * Tokens.scale

                        Repeater {
                            id: cards
                            model: ScriptModel { values: WindowSwitcher.windows }
                            delegate: StyledRect {
                                id: card
                                required property var modelData
                                required property int index
                                readonly property bool selected: index === WindowSwitcher.index
                                readonly property string appIcon: popup.privateScreen
                                    ? Quickshell.iconPath("application-x-executable")
                                    : Icons.getAppIcon(card.modelData?.lastIpcObject?.class ?? "", "application-x-executable")
                                readonly property bool minimized: Hypr.isMinimized(modelData)
                                implicitWidth: popup.cardWidth
                                implicitHeight: popup.cardHeight
                                radius: Tokens.rounding.medium
                                color: selected ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                                border.width: selected ? 3 * Tokens.scale : 0
                                border.color: selected ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 10 * Tokens.scale
                                    spacing: 8 * Tokens.scale

                                    RowLayout {
                                        width: parent.width
                                        spacing: 8 * Tokens.scale
                                        IconImage {
                                            implicitSize: 20 * Tokens.scale
                                            source: card.appIcon
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            textFormat: Text.PlainText
                                            text: popup.privateScreen ? Tr.tr("Window %1").arg(card.index + 1)
                                                : card.modelData?.title || card.modelData?.lastIpcObject?.class || ""
                                            color: card.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                            elide: Text.ElideRight
                                            font: Tokens.font.body.small
                                        }
                                    }

                                    StyledClippingRect {
                                        width: parent.width
                                        height: 112 * Tokens.scale
                                        radius: Tokens.rounding.small
                                        color: Colours.palette.m3surfaceContainerLowest
                                        PreviewLoader {
                                            anchors.fill: parent
                                            id: previewLoader
                                            requested: popup.visible && !popup.privateScreen && !!card.modelData?.wayland && scroller.height > 0
                                                && card.y + card.height > scroller.contentY
                                                && card.y < scroller.contentY + scroller.height
                                            sourceComponent: ScreencopyView {
                                                captureSource: card.modelData?.wayland ?? null
                                                live: (handoff.running || card.selected) && !card.minimized
                                                constraintSize: Qt.size(400, 230)
                                            }
                                        }
                                        Column {
                                            anchors.centerIn: parent
                                            visible: !previewLoader.readyFrame
                                            spacing: 8 * Tokens.scale
                                            IconImage {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                implicitSize: 40 * Tokens.scale
                                                source: card.appIcon
                                            }
                                            StyledText { visible: !popup.privateScreen && card.minimized; text: Tr.tr("Minimized") }
                                        }
                                    }
                                }
                                transform: ButtonPress { input: previewHit }
                                MouseArea {
                                    id: previewHit
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: popup.privateScreen ? Qt.LeftButton : Qt.LeftButton | Qt.MiddleButton
                                    onClicked: mouse => {
                                        if (!WindowSwitcher.opened || !card.modelData
                                                || WindowSwitcher.windows[card.index] !== card.modelData) return;
                                        if (mouse.button === Qt.MiddleButton) {
                                            popup.requestClose(card.modelData);
                                            return;
                                        }
                                        WindowSwitcher.select(card.index);
                                        WindowSwitcher.accept();
                                    }
                                }
                                onSelectedChanged: if (selected) Qt.callLater(scroller.reveal)
                                onYChanged: if (selected) Qt.callLater(scroller.reveal)
                            }
                        }
                    }
                }
            }
        }
    }
}
