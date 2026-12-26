pragma ComponentBehavior: Bound

import QtQuick
import "../../../utils/scripts/wheel.js" as WheelSteps
import QtQuick.Layouts
import Quickshell
import Hyprstack.Services
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.services
import qs.utils
import qs.modules.bar.popouts as BarPopouts

StyledClippingRect {
    id: root
    readonly property var taskWheel: ({})

    required property ShellScreen screen
    required property real maxWidth
    required property BarPopouts.Wrapper popouts
    readonly property alias buttons: taskRepeater
    readonly property var appEntries: ApplicationCatalogue.applications.values
    property Item coordinateRoot: parent
    property Item popupTask: null
    property string draggedKey: ""
    property string dropKey: ""
    property bool dropAfter
    property real dragX
    property string dragName
    property string dragIcon
    property real dragWidth
    property string lastTargets: ""
    readonly property real buttonHeight: Math.max(0, height - Tokens.padding.extraSmall * 2 - 4 * Tokens.scale)
    readonly property real buttonInset: (height - buttonHeight) / 2
    readonly property Item selectionButton: {
        let active = null;
        for (let i = 0; i < taskRepeater.count; ++i) {
            const button = taskRepeater.itemAt(i);
            if (button?.active) active = button;
        }
        return active;
    }

    function lookup(app: string): var {
        return appEntries.find(e => !!e.startupClass && e.startupClass.toLowerCase() === app.toLowerCase())
            ?? ApplicationCatalogue.heuristicLookup(app)
            ?? ApplicationCatalogue.heuristicLookup(app.replace(/-browser$/, ""))
            ?? ApplicationCatalogue.heuristicLookup(app.replace(/\.desktop$/, "").split(".").pop());
    }

    function updateDrag(x: real): void {
        dragX = Math.max(0, Math.min(width - dragWidth, x - dragWidth / 2));
        dropKey = "";
        for (let i = 0; i < taskRepeater.count; i++) {
            const button = taskRepeater.itemAt(i);
            if (!button || button.modelData === draggedKey) continue;
            const start = button.mapToItem(root, 0, 0).x;
            dropKey = button.modelData;
            dropAfter = x > start + button.width / 2;
            if (!dropAfter) break;
        }
    }

    function finishDrag(): void {
        const key = draggedKey, target = dropKey, after = dropAfter;
        draggedKey = dropKey = "";
        Qt.callLater(() => Taskbar.move(key, target, after, groups.map(g => g.key)));
    }

    function reportTargets(): void {
        if (!Hypr.stacking || !visible || !screen || !QsWindow.window) return;
        const targets = [];
        const monitor = Hypr.monitorFor(screen)?.lastIpcObject;
        const originX = monitor?.x ?? screen.x, originY = monitor?.y ?? screen.y;
        const viewport = taskFlickable;
        const content = QsWindow.window.contentItem;
        // Map the viewport once. Its row is unscaled internally, but the
        // panel can be scaled and a button can straddle the clipped edge.
        const start = viewport.mapToItem(content, 0, buttonInset);
        const end = viewport.mapToItem(content, viewport.width, buttonInset + buttonHeight);
        const scaleX = viewport.width > 0 ? (end.x - start.x) / viewport.width : 0;
        const y = Math.round(originY + start.y);
        const h = Math.round(originY + end.y) - y;
        const barTop = Math.round(originY + mapToItem(content, 0, 0).y);
        for (let i = 0; i < taskRepeater.count && h > 0 && scaleX > 0; i++) {
            const button = taskRepeater.itemAt(i);
            if (!button || !button.windows.length) continue;
            const left = button.x - viewport.contentX;
            const right = Math.min(viewport.width, left + button.width);
            if (right <= 0 || left >= viewport.width) continue;
            const x = Math.round(originX + start.x + Math.max(0, left) * scaleX);
            const w = Math.round(originX + start.x + right * scaleX) - x;
            if (w < 1) continue;
            for (const window of button.windows) {
                const ipc = window?.lastIpcObject;
                if (ipc?.address && ipc.stableId)
                    targets.push({ address: ipc.address, id: ipc.stableId, x, y, w, h, barTop });
            }
        }
        const data = JSON.stringify(targets);
        if (data !== lastTargets) {
            lastTargets = data;
            Hypr.setTaskTargets(screen.name, data, "bar");
        }
    }

    function closePopup(): void {
        if (popupTask)
            popupTask.popupOpen = false;
        popupTask = null;
        if (popouts?.currentName === "tasks")
            popouts.close();
    }

    onVisibleChanged: {
        if (!visible) {
            closePopup(); draggedKey = dropKey = "";
            if (screen) Hypr.setTaskTargets(screen.name, [], "bar");
        }
        lastTargets = "";
    }
    Connections {target:Hypr;function onConfigReloaded(){root.lastTargets="";Qt.callLater(root.reportTargets);}}
    onGroupsChanged: Qt.callLater(reportTargets)
    onWidthChanged: Qt.callLater(reportTargets)
    readonly property var groups: {
        if (!visible || !screen) return [];
        const groups = new Map();
        const windows = Hypr.taskWindows(screen).slice().sort((a, b) =>
            a.lastIpcObject.stableId.localeCompare(b.lastIpcObject.stableId));
        for (const window of windows) {
            const app = window.lastIpcObject.class;
            const entry = lookup(app);
            const key = entry?.id ?? app.toLowerCase();
            if (!groups.has(key))
                groups.set(key, { app: app, key: key, entry: entry, windows: [] });
            groups.get(key).windows.push(window);
        }
        for (const key of Taskbar.pinned) {
            if (groups.has(key)) continue;
            const entry = ApplicationCatalogue.byId(key) ?? lookup(key);
            if (entry) groups.set(key, { app: key, key: key, entry: entry, windows: [] });
        }
        return Array.from(groups.values()).sort((a, b) => {
            const ai = Taskbar.order.indexOf(a.key), bi = Taskbar.order.indexOf(b.key);
            return (ai < 0 ? 100000 : ai) - (bi < 0 ? 100000 : bi);
        });
    }

    implicitWidth: Math.min(maxWidth, taskRow.implicitWidth + Tokens.padding.extraSmall * 2)
    implicitHeight: 40 * Tokens.scale
    radius: Tokens.rounding.full
    color: "transparent"

    GroupBackground {}

    onHeightChanged: Qt.callLater(reportTargets)
    Component.onDestruction: if (visible && screen) Hypr.setTaskTargets(screen.name, [], "bar")

    Flickable {
        id: taskFlickable
        readonly property bool overflow: contentWidth > width + 1
        WheelHandler {
            enabled: taskFlickable.overflow && !root.draggedKey
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const horizontal = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y);
                const delta = horizontal ? event.angleDelta.x : event.angleDelta.y;
                const pixels = horizontal ? event.pixelDelta.x : event.pixelDelta.y;
                const step = (taskRepeater.itemAt(0)?.width ?? 0) + taskRow.spacing;
                root.closePopup();
                taskFlickable.cancelFlick();
                taskFlickable.contentX = Math.max(0, Math.min(taskFlickable.contentWidth - taskFlickable.width,
                    taskFlickable.contentX - (pixels || delta / 120 * step)));
                event.accepted = true;
            }
        }
        function revealActive(): void {
            const button = root.selectionButton;
            if (!button || root.draggedKey || root.popupTask || width <= 0) return;
            if (button.x < contentX || button.x + button.width > contentX + width) {
                cancelFlick();
                contentX = Math.max(0, Math.min(contentWidth - width,
                    button.x - (width - button.width) / 2));
            }
        }
        onWidthChanged: Qt.callLater(revealActive)
        onContentXChanged: Qt.callLater(root.reportTargets)
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.extraSmall
        anchors.rightMargin: Tokens.padding.extraSmall
        contentWidth: taskRow.implicitWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        StyledRect {
            id: selection
            property real start
            property real end

            function runAnim(): void {
                const button = root.selectionButton;
                if (!button) return;
                const newStart = button.x;
                const movingLeft = newStart < start;
                const leading = Tokens.anim.durations.expressiveDefaultSpatial;
                const trailing = leading * (Config.bar.workspaces.activeTrail ? 1.5 : 1);
                startAnim.stop(); endAnim.stop();
                startAnim.to = newStart;
                endAnim.to = newStart + button.width;
                startAnim.duration = movingLeft ? leading : trailing;
                endAnim.duration = movingLeft ? trailing : leading;
                startAnim.start(); endAnim.start();
            }

            x: start
            y: root.buttonInset
            width: Math.max(0, end - start)
            height: root.buttonHeight
            radius: Tokens.rounding.full
            color: Colours.palette.m3primary
            visible: !!root.selectionButton
            Anim on start { id: startAnim }
            Anim on end { id: endAnim }
            Connections {
                target: root
                function onSelectionButtonChanged(): void {
                    Qt.callLater(selection.runAnim);
                    Qt.callLater(taskFlickable.revealActive);
                }
            }
            Connections {
                target: root.selectionButton
                function onXChanged(): void { selection.runAnim(); }
                function onWidthChanged(): void { selection.runAnim(); }
            }
            Component.onCompleted: { Qt.callLater(runAnim); Qt.callLater(taskFlickable.revealActive); }
        }

        Row {
            id: taskRow
            spacing: Tokens.spacing.extraSmall

            Repeater {
                id: taskRepeater
                model: ScriptModel { values: root.groups.map(g => g.key) }

                delegate: Item {
                    id: task
                    onXChanged: Qt.callLater(root.reportTargets)
                    onWidthChanged: Qt.callLater(root.reportTargets)

                    required property string modelData
                    readonly property var group: root.groups.find(g => g.key === modelData)
                    readonly property var windows: group?.windows ?? []
                    readonly property bool active: windows.some(w => w === Hypr.activeToplevel && !Hypr.isMinimized(w))
                    readonly property bool minimizing: windows.some(w => Hypr.windowState(w).minimized?.animating)
                    readonly property bool emphasized: root.selectionButton === task
                    readonly property bool allMinimized: windows.length > 0 && windows.every(w => Hypr.isMinimized(w))
                    readonly property bool pinned: Taskbar.pinned.includes(modelData)
                    readonly property var entry: group?.entry
                    readonly property string iconSource: entry?.icon ? Icons.themeIcon(entry.icon, "image-missing") : ""
                    property bool popupOpen
                    property bool menuMode
                    readonly property bool previewOpen: !!root.popouts && root.popouts.hasCurrent && root.popouts.currentName === "tasks" && root.popouts.taskButton === task
                    readonly property bool hovered: mouse.containsMouse || popupOpen || previewOpen
                    readonly property alias pinControl: pinButton
                    onPopupOpenChanged: if (!popupOpen && root.popupTask === task) root.popupTask = null

                    width: Math.min(210 * Tokens.scale, Math.max(100 * Tokens.scale, (root.maxWidth - Tokens.padding.extraSmall * 2
                        - (root.groups.length - 1) * taskRow.spacing) / Math.max(1, root.groups.length)))
                    height: taskFlickable.height
                    opacity: root.draggedKey === modelData ? 0.35 : 1

                    StyledRect {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.buttonInset
                        width: parent.width
                        height: root.buttonHeight
                        radius: Tokens.rounding.full
                        color: task.hovered ? Qt.alpha(task.emphasized ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface, 0.12)
                            : Config.bar.workspaces.occupiedBg && !task.emphasized && !task.allMinimized
                                ? Colours.layer(Colours.palette.m3surfaceContainerHighest, 2) : "transparent"
                    }

                    function showPopup(menu: bool): void {
                        if (root.draggedKey || !root.popouts || !root.screen || (!menu && windows.length === 0)) return;
                        hoverTimer.stop();
                        closeTimer.stop();
                        if (!menu) {
                            if (root.popupTask?.menuMode || Presentation.privateOn(root.screen)) return;
                            menuMode = false;
                            root.popouts.taskButton = task;
                            root.popouts.currentName = "tasks";
                            root.popouts.currentCenter = Qt.binding(() => task.mapToItem(root.coordinateRoot, task.width / 2, 0).x);
                            root.popouts.hasCurrent = true;
                            return;
                        }
                        root.closePopup();
                        menuMode = menu;
                        popupOpen = true;
                        root.popupTask = task;
                    }

                    function act(operation: string, window: HyprlandToplevel): void {
                        hoverTimer.stop();
                        closeTimer.stop();
                        if (!window || !windows.includes(window)) return;
                        root.reportTargets();
                        root.closePopup();
                        Hypr.windowAction(operation, window);
                    }

                    function clickAction(): var {
                        const multiple = windows.length > 1;
                        return { operation: multiple ? "activate" : "task-click",
                            window: WheelSteps.groupTarget(windows, Hypr.activeToplevel, multiple) };
                    }

                    function launch(): void {
                        root.closePopup();
                        entry?.execute();
                    }

                    ScalableIcon {
                        id: appIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 9 * Tokens.scale
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: 20 * Tokens.scale
                        visible: !!task.iconSource && status !== Image.Error
                        source: task.iconSource
                        backer.cache: false
                        opacity: task.allMinimized ? 0.55 : 1
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                    }

                    MaterialIcon {
                        anchors.left: parent.left
                        anchors.leftMargin: 9 * Tokens.scale
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20 * Tokens.scale
                        visible: !appIcon.visible
                        text: Icons.getAppCategoryIcon(task.entry?.id ?? task.group?.app ?? task.modelData, "apps")
                        color: task.emphasized ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        Behavior on color { CAnim {} }
                        opacity: task.allMinimized ? 0.55 : 1
                    }

                    StyledText {
                        anchors.left: parent.left
                        anchors.leftMargin: 37 * Tokens.scale
                        anchors.right: parent.right
                        anchors.rightMargin: (task.windows.length > 1 ? 39 : 9) * Tokens.scale
                        anchors.verticalCenter: parent.verticalCenter
                        text: task.entry?.name ?? task.group?.app ?? task.modelData
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                        color: task.emphasized ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        Behavior on color { CAnim {} }
                        opacity: task.allMinimized ? 0.65 : 1
                    }

                    Item {
                        id: multiplicity
                        objectName: "taskMultiplicity"
                        readonly property int count: Math.min(task.windows.length, 3)
                        readonly property color ink: task.emphasized ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                        anchors.right: parent.right
                        anchors.rightMargin: 10 * Tokens.scale
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24 * Tokens.scale
                        height: 20 * Tokens.scale
                        visible: task.windows.length > 1
                        opacity: task.allMinimized ? 0.55 : 1

                        Repeater {
                            model: multiplicity.count
                            Rectangle {
                                required property int index
                                x: index * 4
                                y: (multiplicity.count - index - 1) * 4
                                width: 15 * Tokens.scale
                                height: 12 * Tokens.scale
                                radius: 3 * Tokens.scale
                                color: task.emphasized ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainer
                                border.width: 1.5
                                border.color: multiplicity.ink
                                Behavior on color { CAnim {} }

                                Rectangle {
                                    x: 3
                                    y: 3
                                    width: parent.width - 6
                                    height: 1 * Tokens.scale
                                    color: multiplicity.ink
                                }
                            }
                        }
                    }

                    transform: ButtonPress { input: mouse }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        property point pressPoint
                        property bool dragged
                        property var pressedAction: null
                        onEntered: {
                            closeTimer.stop();
                            if (!root.draggedKey && !root.popupTask?.menuMode)
                                hoverTimer.restart();
                        }
                        onExited: { hoverTimer.stop(); if (!task.menuMode) closeTimer.restart(); }
                        onPressed: event => {
                            pressPoint = Qt.point(event.x, event.y);
                            dragged = false;
                            hoverTimer.stop();
                            pressedAction = event.button === Qt.LeftButton && task.windows.length ? task.clickAction()
                                : event.button === Qt.MiddleButton ? WheelSteps.closeAction(task.windows, Hypr.activeToplevel) : null;
                        }
                        onPositionChanged: event => {
                            if (!(pressedButtons & Qt.LeftButton)) return;
                            if (!dragged && Math.abs(event.x - pressPoint.x) > 6) {
                                dragged = true;
                                root.closePopup();
                                hoverTimer.stop();
                                root.draggedKey = task.modelData;
                                root.dragName = task.entry?.name ?? task.group?.app ?? task.modelData;
                                root.dragIcon = task.iconSource;
                                root.dragWidth = task.width;
                            }
                            if (dragged) root.updateDrag(task.mapToItem(root, event.x, event.y).x);
                        }
                        onReleased: if (dragged) root.finishDrag()
                        onCanceled: { root.draggedKey = root.dropKey = ""; pressedAction = null; }
                        onClicked: event => {
                            if (dragged) return;
                            if (event.button === Qt.RightButton) {
                                task.showPopup(true);
                            } else if (pressedAction?.window && (pressedAction.operation === "close") === (event.button === Qt.MiddleButton)) {
                                task.act(pressedAction.operation, pressedAction.window);
                            } else if (!task.windows.length && !pressedAction) {
                                task.launch();
                            }
                            pressedAction = null;
                        }
                        onWheel: event => {
                            if (taskFlickable.overflow) {
                                event.accepted = false;
                                return;
                            }
                            if (!task.group || task.windows.length === 0) return;
                            const target = WheelSteps.taskWindow(root.taskWheel, event.angleDelta, task.group, Hypr.activeToplevel);
                            if (target) task.act("activate", target);
                            event.accepted = true;
                        }
                    }

                    Timer {
                        id: hoverTimer
                        interval: 400
                        onTriggered: task.showPopup(false)
                    }

                    Timer {
                        id: closeTimer
                        interval: 250
                        onTriggered: {
                            if (!popupHover.hovered && !mouse.containsMouse) task.popupOpen = false;
                            if (task.previewOpen && root.popouts && !root.popouts.parent?.hovered && !mouse.containsMouse) root.popouts.close();
                        }
                    }

                    PopupWindow {
                        id: popup
                        anchor.item: task
                        anchor.edges: Edges.Top
                        anchor.gravity: Edges.Top
                        anchor.rect.y: -8
                        anchor.rect.width: task.width
                        visible: task.popupOpen && task.menuMode && Hypr.stacking
                        grabFocus: task.menuMode
                        onVisibleChanged: {
                            if (!visible) {
                                task.popupOpen = false;
                                menuView.cancelFlick();
                                menuView.contentY = 0;
                            } else menuBody.forceActiveFocus();
                        }
                        color: "transparent"
                        implicitWidth: Math.min(root.screen.width - 24 * Tokens.scale, 300 * Tokens.scale)
                        implicitHeight: Math.min(root.screen.height * 0.75, menuColumn.implicitHeight + 24 * Tokens.scale)

                        Rectangle {
                            anchors.fill: parent
                            color: Colours.palette.m3surfaceContainerLow
                            border.color: Colours.palette.m3outlineVariant
                            border.width: 1
                            radius: Tokens.rounding.large
                            id: menuBody
                            focus: true
                            property Item focusedRow: null
                            function restoreRow(index: int): void {
                                if (!task.popupOpen || !activeFocus || focusedRow || pinButton.activeFocus || launchButton.activeFocus) return;
                                const next = menuRows.itemAt(Math.min(index, menuRows.count - 1));
                                if (next) next.forceActiveFocus(Qt.TabFocusReason);
                            }
                            function reveal(item: Item): void {
                                menuView.cancelFlick();
                                const top = item.mapToItem(menuColumn, 0, 0).y;
                                if (top < menuView.contentY) menuView.contentY = top;
                                else if (top + item.height > menuView.contentY + menuView.height)
                                    menuView.contentY = top + item.height - menuView.height;
                            }
                            Keys.onPressed: event => {
                                const key = event.key;
                                if (![Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown].includes(key)) return;
                                const rows = [];
                                if (pinButton.visible) rows.push(pinButton, launchButton);
                                for (let i = 0; i < menuRows.count; ++i) {
                                    const row = menuRows.itemAt(i);
                                    if (row) rows.push(row);
                                }
                                if (!rows.length) return;
                                const current = rows.findIndex(row => row.activeFocus);
                                const tab = key === Qt.Key_Tab || key === Qt.Key_Backtab;
                                const up = key === Qt.Key_Up || key === Qt.Key_PageUp || key === Qt.Key_Backtab
                                    || (tab && (event.modifiers & Qt.ShiftModifier));
                                let next = current + (up ? -1 : 1);
                                if (key === Qt.Key_Home) next = 0;
                                else if (key === Qt.Key_End) next = rows.length - 1;
                                else if (current < 0) next = up ? rows.length - 1 : 0;
                                else if (key === Qt.Key_PageUp || key === Qt.Key_PageDown) {
                                    const origin = rows[current].y;
                                    while (next > 0 && next < rows.length - 1 &&
                                           Math.abs(rows[next].y - origin) < menuView.height - rows[next].height)
                                        next += up ? -1 : 1;
                                }
                                if (tab) next = (next + rows.length) % rows.length;
                                if (key === Qt.Key_PageUp || key === Qt.Key_PageDown) {
                                    menuView.cancelFlick();
                                    menuView.contentY = Math.max(0, Math.min(menuView.contentHeight - menuView.height,
                                        menuView.contentY + (up ? -1 : 1) * menuView.height));
                                }
                                const target = rows[Math.max(0, Math.min(next, rows.length - 1))];
                                target.forceActiveFocus(Qt.TabFocusReason);
                                if (next <= 0) { menuView.cancelFlick(); menuView.contentY = 0; }
                                else menuBody.reveal(target);
                                event.accepted = true;
                            }
                            Keys.onEscapePressed: task.popupOpen = false

                            HoverHandler {
                                id: popupHover
                                onHoveredChanged: {
                                    if (hovered) closeTimer.stop();
                                    else if (!task.menuMode) closeTimer.restart();
                                }
                            }

                            Flickable {
                                id: menuView
                                anchors.fill: parent
                                anchors.margins: 12 * Tokens.scale
                                contentWidth: width
                                contentHeight: menuColumn.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                onVisibleChanged: if (!visible) { cancelFlick(); contentY = 0; }

                                Column {
                                    id: menuColumn
                                    width: menuView.width
                                    visible: task.menuMode
                                    spacing: 4 * Tokens.scale

                                    StyledText {
                                        width: parent.width
                                        text: task.entry?.name ?? task.group?.app ?? task.modelData
                                        elide: Text.ElideRight
                                        font: Tokens.font.body.medium
                                    }

                                    TaskMenuButton {
                                        id: pinButton
                                        onActiveFocusChanged: if (activeFocus) menuBody.focusedRow = null
                                        objectName: "taskPinButton"
                                        width: parent.width
                                        visible: !!task.entry
                                        text: task.pinned ? Tr.tr("Unpin from taskbar") : Tr.tr("Pin to taskbar")
                                        onClicked: {
                                            root.closePopup();
                                            Taskbar.togglePin(task.modelData);
                                        }
                                    }

                                    TaskMenuButton {
                                        id: launchButton
                                        onActiveFocusChanged: if (activeFocus) menuBody.focusedRow = null
                                        width: parent.width
                                        visible: !!task.entry
                                        text: Tr.tr("Open new window")
                                        onClicked: task.launch()
                                    }

                                    Repeater {
                                        id: menuRows
                                        model: ScriptModel { values: task.popupOpen && task.menuMode ? task.windows : [] }
                                        onItemRemoved: (index, item) => {
                                            if (!task.popupOpen || menuBody.focusedRow !== item) return;
                                            menuBody.focusedRow = null;
                                            menuBody.forceActiveFocus();
                                            // Repeater reindexes the survivors after itemRemoved.
                                            // Restore the title only, never the previous close action.
                                            Qt.callLater(menuBody.restoreRow, index);
                                        }
                                        delegate: Column {
                                            id: menuWindow
                                            activeFocusOnTab: true
                                            onActiveFocusChanged: {
                                                if (activeFocus) {
                                                    menuBody.focusedRow = menuWindow;
                                                    menuBody.reveal(menuWindow);
                                                }
                                                else actions.selectedAction = null;
                                            }
                                            onYChanged: if (activeFocus) menuBody.reveal(menuWindow)
                                            Keys.onLeftPressed: actions.stepSelection(-1)
                                            Keys.onRightPressed: actions.stepSelection(1)
                                            Keys.onReturnPressed: actions.invokeSelection()
                                            Keys.onEnterPressed: actions.invokeSelection()
                                            Keys.onSpacePressed: actions.invokeSelection()
                                            required property int index
                                            required property HyprlandToplevel modelData
                                            width: menuColumn.width
                                            spacing: 4 * Tokens.scale
                                            StyledText {
                                                width: parent.width
                                                text: Presentation.privateOn(root.screen)
                                                    ? Tr.tr("Window %1").arg(menuWindow.index + 1)
                                                    : menuWindow.modelData?.title ?? ""
                                                elide: Text.ElideRight
                                                font: Tokens.font.body.small
                                                color: (menuWindow.activeFocus && !actions.selectedAction) || titleHit.containsMouse ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                                opacity: (menuWindow.activeFocus && !actions.selectedAction) || titleHit.containsMouse ? 1 : 0.9
                                                MouseArea {
                                                    id: titleHit
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    hoverEnabled: true
                                                    Accessible.role: Accessible.Button
                                                    Accessible.name: parent.text
                                                    Accessible.onPressAction: task.act("activate", menuWindow.modelData)
                                                    onClicked: task.act("activate", menuWindow.modelData)
                                                }
                                            }
                                            BarPopouts.WindowActions {
                                                id: actions
                                                window: menuWindow.modelData
                                                showActivate: true
                                                spacing: 6 * Tokens.scale
                                                onRequested: operation => task.act(operation, menuWindow.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        z: 10
        visible: !!root.draggedKey
        x: root.dragX
        y: root.buttonInset
        width: root.dragWidth
        height: root.buttonHeight
        color: Colours.palette.m3surfaceContainerHighest
        radius: Tokens.rounding.full
        border.color: Colours.palette.m3primary
        ScalableIcon {
            anchors.left: parent.left
            anchors.leftMargin: 9 * Tokens.scale
            anchors.verticalCenter: parent.verticalCenter
            implicitSize: 20 * Tokens.scale
            source: root.dragIcon
        }
        StyledText {
            anchors.left: parent.left
            anchors.leftMargin: 37 * Tokens.scale
            anchors.right: parent.right
            anchors.rightMargin: 9 * Tokens.scale
            anchors.verticalCenter: parent.verticalCenter
            text: root.dragName
            elide: Text.ElideRight
            font: Tokens.font.body.small
        }
    }

    Rectangle {
        z: 11
        visible: !!root.draggedKey && !!root.dropKey
        y: root.buttonInset
        x: {
            const index = root.groups.findIndex(g => g.key === root.dropKey);
            const button = taskRepeater.itemAt(index);
            return button ? button.mapToItem(root, 0, 0).x + (root.dropAfter ? button.width + 2 : -4) : 0;
        }
        width: 2 * Tokens.scale
        height: root.buttonHeight
        color: Colours.palette.m3primary
    }

    component TaskMenuButton: Rectangle {
        required property string text
        signal clicked
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onSpacePressed: clicked()
        implicitHeight: 34 * Tokens.scale
        radius: Tokens.rounding.small
        color: activeFocus ? Colours.palette.m3secondaryContainer : click.containsMouse ? Colours.palette.m3surfaceContainerHigh : "transparent"
        StyledText {
            anchors.fill: parent
            anchors.leftMargin: 6 * Tokens.scale
            verticalAlignment: Text.AlignVCenter
            text: parent.text
            elide: Text.ElideRight
            color: parent.activeFocus ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
            font: Tokens.font.body.small
        }
        transform: ButtonPress { input: click }
        MouseArea {
            id: click
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }
}
