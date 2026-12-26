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
