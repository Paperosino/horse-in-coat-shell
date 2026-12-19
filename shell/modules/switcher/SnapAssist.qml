pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.misc
import qs.services
import qs.utils

StyledWindow {
    id: root
    required property bool blocked
    property var offer: null
    readonly property real unit: Tokens.scale
    readonly property var windows: !offer ? [] : Hypr.toplevels.values.filter(w => {
        const ipc = w.lastIpcObject;
        return ipc?.mapped && offer.candidates[ipc.stableId] === ipc.address &&
               (offer.workspaceName !== undefined ? ipc.workspace?.name === offer.workspaceName : ipc.workspace?.id === offer.workspace);
    }).sort((a,b) => a.lastIpcObject.focusHistoryID - b.lastIpcObject.focusHistoryID)
    name: "snap-assist"
    screen: Screens.screens.find(s => s.name === offer?.monitor) ?? Screens.screens[0]
    visible: !!offer && !blocked && Hypr.stacking && windows.length > 0 && Screens.screens.some(s => s.name === offer.monitor)
    color: "transparent"
    anchors { left: true; right: true; top: true; bottom: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function dismiss(): void {
        offer = null;
    }
    function choose(index: int): void {
        const id = windows[index]?.lastIpcObject?.stableId;
        if (!offer || !id || !/^[0-9a-f]+$/i.test(id)) return;
        const serial = offer.serial;
        dismiss();
        Hypr.extras.message(`eval hyprstack_layouts.choose_snap(${serial}, '${id}')`);
    }
    onBlockedChanged: if (blocked) dismiss()
    onVisibleChanged: if (!visible && offer) dismiss()
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "custom" && event.data.startsWith("hics-snap:")) {
                if (root.blocked || !Hypr.stacking) return;
                try {
                    const next = JSON.parse(event.data.slice(10));
                    if (!Number.isSafeInteger(next.serial) || !next.candidates || !next.source ||
                            ![next.x,next.y,next.width,next.height].every(Number.isFinite)) return;
                    root.offer = next;
                    if (!root.visible) { root.dismiss(); return; }
                    grid.currentIndex = 0;
                    grid.forceActiveFocus();
                    grid.positionViewAtBeginning();
                } catch (error) { root.dismiss(); }
            } else if (root.offer && (["workspace", "focusedmon", "configreloaded", "monitorremoved"].includes(event.name)
                       || (event.name === "closewindow" && "0x"+event.data === root.offer.origin))) root.dismiss();
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.dismiss()
    }
    StyledRect {
        id: panel
        readonly property real gap: 12 * root.unit
        x: (root.offer?.x ?? 0) + gap
        y: (root.offer?.y ?? 0) + gap
        width: Math.max(0,(root.offer?.width ?? 0) - 2*gap)
        height: Math.max(0,(root.offer?.height ?? 0) - 2*gap)
        radius: Tokens.rounding.large
        color: Colours.palette.m3surfaceContainer
        clip: true
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: panel.gap
            spacing: panel.gap / 2
            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: panel.gap
                    text: Tr.tr("Choose a window")
                    font: Tokens.font.title.medium
                    elide: Text.ElideRight
                }
                IconButton {
                    icon: "close"
                    Accessible.name: Tr.tr("Close")
                    onClicked: root.dismiss()
                }
            }
            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                focus: true
                model: root.windows
                readonly property int columns: Math.max(1,Math.min(count,4,Math.floor(width/(210*root.unit))))
                cellWidth: Math.max(1,Math.floor(width/columns))
                cellHeight: Math.max(96*root.unit,Math.min(count === 1 ? height : 300*root.unit,height/Math.max(1,Math.min(Math.ceil(count/columns),Math.floor(height/(160*root.unit))))))
                Keys.onEscapePressed: root.dismiss()
                Keys.onReturnPressed: root.choose(currentIndex)
                Keys.onEnterPressed: root.choose(currentIndex)
                delegate: StyledRect {
                    id: card
                    required property int index
                    required property var modelData
                    width: Math.max(1,grid.cellWidth - 6*root.unit)
                    height: grid.cellHeight - 6*root.unit
                    radius: Tokens.rounding.medium
                    color: GridView.isCurrentItem ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                    border.width: GridView.isCurrentItem ? 2*root.unit : 0
                    border.color: Colours.palette.m3primary
                    transform: ButtonPress { input: hit }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: panel.gap
                        RowLayout {
                            Layout.fillWidth: true
                            IconImage {
                                implicitSize: 22*root.unit
                                source: Icons.getAppIcon(card.modelData?.lastIpcObject?.class ?? "", "application-x-executable")
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: card.modelData?.title || card.modelData?.lastIpcObject?.class || ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font: Tokens.font.body.small
                            }
                        }
                        StyledRect {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Tokens.rounding.small
                            color: Colours.palette.m3surfaceContainerLowest
                            IconImage {
                                anchors.centerIn: parent
                                visible: !(preview.item as ScreencopyView)?.hasContent
                                implicitSize: Math.min(parent.height,44*root.unit)
                                source: Icons.getAppIcon(card.modelData?.lastIpcObject?.class ?? "", "application-x-executable")
                            }
                            Loader {
                                id: preview
                                anchors.fill: parent
                                active: root.visible && !!card.modelData?.wayland && width > 0 && height > 0
                                sourceComponent: ScreencopyView {
                                    captureSource: card.modelData?.wayland ?? null
                                    live: false
                                    constraintSize: Qt.size(540,320)
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: grid.currentIndex = card.index
                        onClicked: root.choose(card.index)
                    }
                }
            }
        }
    }
}
