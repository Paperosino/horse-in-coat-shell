// The focused client wins over stale IPC history. A pinned overlay does not
// change the presentation beneath it. Never borrow focus from another output.
function presented(monitor, workspace, active, minimized) {
    if (!monitor || !workspace) return false;
    let best = Infinity;
    let fullscreen = false;
    for (const window of workspace.toplevels.values) {
        const ipc = window.lastIpcObject;
        if (!ipc || ipc.monitor !== monitor.id || ipc.hidden || ipc.mapped === false ||
            ipc.pinned || minimized(window)) continue;
        if (window === active) return ipc.fullscreen > 1;
        const rank = ipc.focusHistoryID >= 0 ? ipc.focusHistoryID : Number.MAX_SAFE_INTEGER;
        if (rank < best) {
            best = rank;
            fullscreen = ipc.fullscreen > 1;
        }
    }
    return fullscreen;
}
