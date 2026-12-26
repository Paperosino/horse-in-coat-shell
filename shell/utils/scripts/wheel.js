.pragma library

// Each input surface owns its own accumulator. Never keep a window reference.
function step(state, delta, key, now = Date.now()) {
    if (!delta) return 0;
    if (key !== state.key || now < state.time || now - state.time > 300 || delta * state.rest < 0)
        state.rest = 0;
    state.key = key;
    state.time = now;
    state.rest = (state.rest || 0) + delta;
    if (Math.abs(state.rest) < 120) return 0;
    state.rest %= 120;
    return Math.sign(delta);
}

function taskWindow(state, angle, group, active) {
    const delta = Math.abs(angle.x) > Math.abs(angle.y) ? angle.x : angle.y;
    const direction = step(state, delta, group.key);
    if (!direction || !group.windows.length) return null;
    const windows = group.windows;
    const current = windows.indexOf(active);
    if (current < 0) return windows[direction > 0 ? 0 : windows.length - 1];
    if (windows.length === 1) return null;
    return windows[(current + direction + windows.length) % windows.length];
}

// Group order is stable across focus changes. Only consult focus history
// when entering a group, otherwise three or more windows would ping-pong.
function groupTarget(windows, active, cycle) {
    if (!windows.length) return null;
    const index = active ? windows.indexOf(active) : -1;
    if (index >= 0) return cycle ? windows[(index + 1) % windows.length] : active;
    let best = windows[0], rank = Infinity;
    for (const window of windows) {
        const age = window?.lastIpcObject?.focusHistoryID;
        if (Number.isFinite(age) && age >= 0 && age < rank) {
            best = window;
            rank = age;
            if (age === 0) break;
        }
    }
    return best;
}

// Capture the exact client on press. The caller must still check membership
// on release, even when the pinned delegate has survived a client restart.
function captureAction(operation, window) {
    return { operation, window, stableId: window?.lastIpcObject?.stableId };
}

function matchesAction(action) {
    return !!action?.window && action.stableId === action.window.lastIpcObject?.stableId;
}

function closeAction(windows, active) {
    if (!windows?.length) return null;
    return captureAction("close", active && windows.includes(active) ? active : windows[0]);
}

function middleAction(mode, windows, active, entry, overview) {
    if (mode === "none") return null;
    if (mode === "launch" || !windows?.length)
        return entry ? { operation: "launch", middle: true, entry, overview } : null;
    return closeAction(windows, active);
}
