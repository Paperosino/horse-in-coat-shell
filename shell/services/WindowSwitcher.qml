pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Singleton {
    id: root

    property bool opened
    property var windows: []
    property var history: []
    property int index
    property int preferredColumn: -1
    signal reselected()
    function select(position: int): void {
        preferredColumn = -1;
        if (index === position) reselected();
        else index = position;
    }
    property ShellScreen screen
    readonly property var selected: windows[index] ?? null
    readonly property var candidates: opened ? taskList() : []
    function taskList(): var {
        if (!Hypr.switcherCurrentWorkspace)
            return Hypr.toplevels.values.filter(w => Hypr.taskCandidate(w));

        const monitor = Hypr.focusedMonitor;
        const special = monitor?.lastIpcObject?.specialWorkspace;
        const current = special?.name ? special : monitor?.activeWorkspace;
        if (!current) return [];
        const desktop = Hypr.workspaceId(current);
        return Hypr.toplevels.values.filter(w => {
            if (!Hypr.taskCandidate(w)) return false;
            const hidden = Hypr.windowState(w).minimized;
            const ipc = w.lastIpcObject;
            if (hidden ? hidden.monitor !== monitor.name : ipc.monitor !== monitor.id) return false;
            // Pinned windows also belong to a special desktop over their output.
            return !!(hidden?.pinned || ipc.pinned) || Hypr.homeId(w) === desktop;
        });
    }

    // A newly focused client can receive its IPC identity after activation.
    readonly property string activeId: Hypr.activeToplevel?.lastIpcObject?.stableId ?? ""
    onActiveIdChanged: remember()
    function remember(): void {
        const id = activeId;
        if (id && history[0] !== id) history = [id, ...history.filter(value => value !== id)].slice(0, 200);
    }

    function step(direction: int): void {
        if (!Hypr.stacking) return;
        if (!opened) {
            screen = Screens.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Screens.screens[0] ?? null;
            if (!screen) { close(); return; }
            const ranks = new Map(history.map((id, position) => [id, position]));
            const rank = w => {
                const ipc = w.lastIpcObject;
                return ranks.get(ipc.stableId) ?? (ipc.focusHistoryID >= 0 ? 200 + ipc.focusHistoryID : Infinity);
            };
            windows = taskList().sort((a, b) => rank(a) - rank(b));
            if (!windows.length) { close(); return; }
            index = windows.indexOf(Hypr.activeToplevel);
            if (index < 0) index = direction > 0 ? -1 : 0;
            opened = true;
        }
        select((index + direction + windows.length) % windows.length);
    }

    function moveRow(direction: int, columns: int, wrap = true): void {
        if (!opened || !windows.length || columns < 1) return;
        const rows = Math.ceil(windows.length / columns);
        const target = Math.floor(index / columns) + direction;
        const row = wrap ? (target + rows) % rows : Math.max(0, Math.min(rows - 1, target));
        // Preserve the intended column across a short final row.
        if (preferredColumn < 0 || preferredColumn >= columns)
            preferredColumn = index % columns;
        const next = Math.min(row * columns + preferredColumn, windows.length - 1);
        if (next === index) reselected();
        else index = next;
    }

    function close(notifyCompositor = true): void {
        opened = false;
        windows = [];
        if (notifyCompositor && Hypr.usingLua)
            Hypr.extras.message("eval if hyprstack_layouts then hyprstack_layouts.end_switcher() end");
    }

    function accept(notifyCompositor = true): void {
        const window = selected;
        close(notifyCompositor);
        if (window?.lastIpcObject?.mapped) Hypr.windowAction("activate", window);
    }

    onCandidatesChanged: {
        if (!opened) return;
        const current = selected;
        const remaining = new Set(candidates);
        const kept = windows.filter(w => remaining.has(w));
        if (kept.length === windows.length) return;
        windows = kept;
        if (!windows.length) { close(); return; }
        const next = windows.indexOf(current);
        // Removing a client is not a horizontal navigation command.
        index = next >= 0 ? next : Math.min(index, windows.length - 1);
        reselected();
    }

    Connections {
        target: Screens
        function onScreensChanged(): void {
            if (root.opened && !Screens.screens.includes(root.screen)) root.close();
        }
    }
    Component.onCompleted: remember()
    Connections {
        target: Hypr
        function onActiveToplevelChanged(): void {
            if (root.opened) root.close();
        }
        function onStackingChanged(): void { root.close(); }
        function onConfigReloaded(): void { root.close(); }
    }
}
