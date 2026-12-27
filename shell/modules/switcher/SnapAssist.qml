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
    property var windows: []
    readonly property var eligible: {
        if (!offer) return [];
        const monitor = Hypr.monitorFor(screen);
        if (!monitor || monitor.name !== offer.monitor) return [];
        let sourcePresent = false;
        const matches = [];
        for (const w of Hypr.toplevels.values) {
            const ipc = w?.lastIpcObject;
            if (!ipc?.mapped || ipc.pinned || ipc.fullscreen === 2 || ipc.monitor !== monitor.id || Hypr.isMinimized(w)) continue;
            if (offer.workspaceName !== undefined ? ipc.workspace?.name !== offer.workspaceName
                                                 : ipc.workspace?.id !== offer.workspace) continue;
            if (ipc.stableId === offer.source && ipc.address === offer.origin) sourcePresent = true;
            else if (offer.candidates[ipc.stableId] === ipc.address) matches.push(w);
        }
        // Silent moves need not emit a workspace change. Release the exclusive
        // keyboard layer as soon as its original window leaves the offer.
        return sourcePresent ? matches : [];
    }
    // Keep card positions stable when Hyprland republishes focus history.
    onEligibleChanged: {
        if (!offer || !windows.length) return;
        const remaining = new Set(eligible);
        const kept = windows.filter(w => remaining.has(w));
        if (kept.length === windows.length) return;
        const index = grid.currentIndex;
        const selected = kept.indexOf(windows[index]);
        if (grid.preferredColumn < 0 && index >= 0)
            grid.preferredColumn = index % grid.columns;
        windows = kept;
        if (kept.length) grid.currentIndex = selected >= 0 ? selected : Math.max(0, Math.min(index, kept.length - 1));
    }
    name: "snap-assist"
    readonly property bool privateScreen: Presentation.privateOn(screen)
    screen: Screens.screens.find(s => s.name === offer?.monitor) ?? Screens.screens[0]
    visible: !!offer && !blocked && Hypr.stacking && windows.length > 0 && Screens.screens.some(s => s.name === offer.monitor)
    color: "transparent"
    anchors { left: true; right: true; top: true; bottom: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // The first export can still contain the outgoing focus transform.
    // Refresh through the handoff, then stream only the selection.
    Timer { id: handoff; interval: 400 }
    function discard(serial: int): void {
        Hypr.extras.message(`eval if hyprstack_layouts and hyprstack_layouts.dismiss_snap then hyprstack_layouts.dismiss_snap(${serial}) end`);
    }
    function dismiss(notify = true): void {
        const serial = offer?.serial;
        handoff.stop();
        offer = null;
        windows = [];
        if (notify && Number.isSafeInteger(serial)) discard(serial);
    }
    function choose(index: int): void {
        if (!visible || !windows[index] || !eligible.includes(windows[index])) return;
        const id = windows[index].lastIpcObject?.stableId;
        if (!offer || !id || !/^[0-9a-f]+$/i.test(id)) return;
        const serial = offer.serial;
        dismiss(false);
        Hypr.extras.message(`eval hyprstack_layouts.choose_snap(${serial}, '${id}')`);
    }
    onBlockedChanged: if (blocked) dismiss()
    onVisibleChanged: if (!visible && offer) dismiss()
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "custom" && event.data.startsWith("hics-snap:")) {
                try {
                    const next = JSON.parse(event.data.slice(10));
                    if (!Number.isSafeInteger(next.serial) || !next.candidates || !next.source ||
                            ![next.x,next.y,next.width,next.height].every(Number.isFinite)) return;
                    root.dismiss(false);
                    if (root.blocked || !Hypr.stacking) { root.discard(next.serial); return; }
                    handoff.restart();
                    root.offer = next;
                    const rank = w => w.lastIpcObject.focusHistoryID >= 0 ? w.lastIpcObject.focusHistoryID : Infinity;
                    root.windows = root.eligible.slice().sort((a,b) => rank(a) - rank(b));
                    if (!root.visible) { root.dismiss(); return; }
                    grid.preferredColumn = -1;
                    grid.currentIndex = 0;
                    grid.forceActiveFocus();
                    grid.positionViewAtBeginning();
                } catch (error) { root.dismiss(); }
            } else if (root.offer && event.name === "custom" && event.data === "hics-snap-cancel:" + root.offer.serial) {
                root.dismiss(false);
            } else if (root.offer && (["workspace", "focusedmon", "configreloaded"].includes(event.name)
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
        // Keep the offer and selection alive across output and dock changes.
        // Older compositor sessions only supply the original pixel rectangle.
        readonly property rect slot: {
            const offer = root.offer;
            if (!offer) return Qt.rect(0, 0, 0, 0);
            const f = offer.fraction;
            if (!Array.isArray(f) || f.length !== 4 || !f.every(v => Number.isFinite(v) && v >= 0 && v <= 1)
                    || f[0] >= f[2] || f[1] >= f[3])
                return Qt.rect(offer.x, offer.y, offer.width, offer.height);
            const reserved = Hypr.monitorFor(root.screen)?.lastIpcObject.reserved;
            if (!reserved || reserved.length !== 4)
                return Qt.rect(offer.x, offer.y, offer.width, offer.height);
            const w = Math.max(0, root.width - reserved[0] - reserved[2]);
            const h = Math.max(0, root.height - reserved[1] - reserved[3]);
            const left = Math.round(w * f[0]), top = Math.round(h * f[1]);
            return Qt.rect(reserved[0] + left, reserved[1] + top,
                           Math.round(w * f[2]) - left, Math.round(h * f[3]) - top);
        }
        x: slot.x + gap
        y: slot.y + gap
        width: Math.max(0, slot.width - 2 * gap)
        height: Math.max(0, slot.height - 2 * gap)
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
                    layer.enabled: root.visible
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
                objectName: "snapCandidates"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                focus: true
                model: ScriptModel { values: root.windows }
                readonly property int columns: Math.max(1,Math.min(count,4,Math.floor(width/(210*root.unit))))
                cellWidth: Math.max(1,Math.floor(width/columns))
                cellHeight: Math.max(96*root.unit,Math.min(count === 1 ? height : 300*root.unit,height/Math.max(1,Math.min(Math.ceil(count/columns),Math.floor(height/(160*root.unit))))))
                property int preferredColumn: -1
                onColumnsChanged: preferredColumn = -1
                Keys.onPressed: event => {
                    if (!count) return;
                    const paging = event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown;
                    const vertical = (paging && count > columns) || event.key === Qt.Key_Up || event.key === Qt.Key_Down;
                    if (paging && count <= columns) {
                        currentIndex = event.key === Qt.Key_PageUp ? 0 : count - 1;
                    } else if (vertical) {
                        if (preferredColumn < 0) preferredColumn = currentIndex % columns;
                        const distance = paging ? Math.max(1, Math.floor(height / cellHeight)) : 1;
                        const up = event.key === Qt.Key_Up || event.key === Qt.Key_PageUp;
                        const target = Math.floor(currentIndex / columns) + (up ? -distance : distance);
                        const row = Math.max(0, Math.min(Math.ceil(count / columns) - 1, target));
                        currentIndex = Math.min(row * columns + preferredColumn, count - 1);
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                        preferredColumn = -1;
                        return; // Keep GridView's native horizontal and RTL navigation.
                    } else if (event.key === Qt.Key_Home) currentIndex = 0;
                    else if (event.key === Qt.Key_End) currentIndex = count - 1;
                    else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) currentIndex = (currentIndex + count - 1) % count;
                    else if (event.key === Qt.Key_Tab) currentIndex = (currentIndex + 1) % count;
                    else return;
                    if (!vertical) preferredColumn = -1;
                    cancelFlick();
                    positionViewAtIndex(currentIndex, GridView.Contain);
                    event.accepted = true;
                }
                Keys.onEscapePressed: root.dismiss()
                Keys.onReturnPressed: root.choose(currentIndex)
                Keys.onEnterPressed: root.choose(currentIndex)
                delegate: StyledRect {
                    id: card
                    required property int index
                    required property var modelData
                    readonly property string appIcon: root.privateScreen
                        ? Quickshell.iconPath("application-x-executable")
                        : Icons.getAppIcon(card.modelData?.lastIpcObject?.class ?? "", "application-x-executable")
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
                                source: card.appIcon
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.privateScreen ? Tr.tr("Window %1").arg(card.index + 1)
                                    : card.modelData?.title || card.modelData?.lastIpcObject?.class || ""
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
                                visible: !preview.readyFrame
                                implicitSize: Math.min(parent.height,44*root.unit)
                                source: card.appIcon
                            }
                            PreviewLoader {
                                id: preview
                                anchors.fill: parent
                                requested: root.visible && !root.privateScreen && !!card.modelData?.wayland && width > 0 && height > 0
                                    && card.y + card.height > grid.contentY && card.y < grid.contentY + grid.height
                                sourceComponent: ScreencopyView {
                                    captureSource: card.modelData?.wayland ?? null
                                    live: grid.currentIndex === card.index || handoff.running
                                    constraintSize: Qt.size(540,320)
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: {
                            grid.preferredColumn = -1;
                            grid.currentIndex = card.index;
                        }
                        onClicked: if (card.modelData && root.windows[card.index] === card.modelData)
                            root.choose(card.index)
                    }
                }
            }
        }
    }
}
