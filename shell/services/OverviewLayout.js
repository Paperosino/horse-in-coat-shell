.pragma library

// Logical monitor coordinates. Hyprland renders these transforms directly;
// clients keep their real size, workspace and layout throughout the overview.
function grid(windows, width, height) {
    if (!windows.length) return [];
    var margin = Math.min(48, width * 0.045);
    var top = Math.min(48, height * 0.06), bottom = top;
    var areaW = Math.max(1, width - margin * 2), areaH = Math.max(1, height - top - bottom);
    var density = Math.max(1, Math.ceil(Math.sqrt(windows.length * areaH / areaW)));
    var gap = Math.min(28, areaW * 0.025, areaH / (density * 3));
    var best = {score: -1};
    var previousRows = 0;
    for (var columns = 1; columns <= windows.length; columns++) {
        var rows = Math.ceil(windows.length / columns);
        // For equal row counts extra columns only shrink the available width.
        // Ties already favour the first layout, so score each row count once.
        if (rows === previousRows) continue;
        previousRows = rows;
        var cellW = (areaW - gap * (columns - 1)) / columns;
        var cellH = (areaH - gap * (rows - 1)) / rows;
        if (cellW <= 0 || cellH <= 0) continue;
        var score = 0;
        windows.forEach(function(win) {
            var ext = win.extents || {};
            var scale = Math.min(cellW / (win.width + (ext.left || 0) + (ext.right || 0)),
                cellH / (win.height + (ext.top || 0) + (ext.bottom || 0)), 0.82);
            score += win.width * win.height * scale * scale;
        });
        if (score > best.score) best = {score: score, columns: columns, cellW: cellW, cellH: cellH, rows: rows};
    }
    return windows.map(function(win, index) {
        var ext = win.extents || {};
        var outerW = win.width + (ext.left || 0) + (ext.right || 0);
        var outerH = win.height + (ext.top || 0) + (ext.bottom || 0);
        var scale = Math.min(best.cellW / outerW, best.cellH / outerH, 0.82);
        var w = win.width * scale, h = win.height * scale;
        var row = Math.floor(index / best.columns), col = index % best.columns;
        var rowCount = Math.min(best.columns, windows.length - row * best.columns);
        var rowWidth = rowCount * best.cellW + (rowCount - 1) * gap;
        return {address: win.address, gridRow: row,
            x: (width - rowWidth) / 2 + col * (best.cellW + gap) + (best.cellW - outerW * scale) / 2 + (ext.left || 0) * scale,
            y: top + row * (best.cellH + gap) + (best.cellH - outerH * scale) / 2 + (ext.top || 0) * scale,
            width: w, height: h};
    });
}

// Float-mode workspaces keep their own grids, including an empty neighbour
// that can receive a drop. They share the same vertical ribbon interaction.
function stacking(snapshot, width, height, workspace, inset) {
    inset = inset || 0;
    height = Math.max(1, height - inset);
    var ids = snapshot.workspaces || [workspace];
    var selected = Math.max(0, ids.indexOf(workspace));
    var stride = height * 0.72, frames = [], rows = [];
    const groups = groupWindows(snapshot);
    ids.forEach(function(id, index) {
        var y = inset + (height - stride) / 2 + (index - selected) * stride;
        var local = grid(groups.get(id) || [], width, stride);
        local.forEach(function(frame) { frames.push(Object.assign({}, frame, {y: frame.y + y})); });
        rows.push({workspace:id, x:16, y:y+8, width:width-32, height:stride-16, originX:0, originY:y});
    });
    return {frames:frames, rows:rows, worldFrames:frames, worldRows:rows, camera:{x:0,y:0,zoom:1}};
}

// Trim only the empty ends. Empty workspaces inside the occupied range remain
// part of the ribbon, including when more than one separates two occupied ones.
// IDs survive drag reordering. Prefer the previous visual neighbour on ties.
function survivingDesktop(previous, ids, selected, active) {
    if (!ids.length || ids.includes(selected)) return selected;
    const index = previous.indexOf(selected);
    if (index >= 0) {
        const live = new Set(ids);
        for (let distance = 1; distance < previous.length; ++distance) {
            if (live.has(previous[index - distance])) return previous[index - distance];
            if (live.has(previous[index + distance])) return previous[index + distance];
        }
    }
    return ids.includes(active) ? active : ids[0];
}

function workspaceIds(snapshot) {
    if (snapshot.dynamicDesktops) return snapshot.workspaces || [];
    var ids = snapshot.workspaces || [], windows = snapshot.windows || [];
    const used = new Set(windows.map(w => w.workspace));
    var occupied = ids.filter(id => used.has(id));
    if (!occupied.length) return ids.slice(0, Math.min(2, ids.length));
    var firstIdx = ids.indexOf(occupied[0]);
    var lastIdx = ids.indexOf(occupied[occupied.length - 1]);
    if (snapshot.workspace && ids.includes(snapshot.workspace)) {
        var curIdx = ids.indexOf(snapshot.workspace);
        firstIdx = Math.min(firstIdx, curIdx);
        lastIdx = Math.max(lastIdx, curIdx);
    }
    if (lastIdx + 1 < ids.length) {
        lastIdx = lastIdx + 1;
    }
    return ids.slice(firstIdx, lastIdx + 1);
}

function scrolling(snapshot, width, height, selected, workspace, inset) {
    var zoom = 0.4;
    // Keep the workspace ribbon perpendicular to the application's tape.
    // Portrait applications can extend vertically beyond the viewport without
    // overlapping the next workspace's windows in overview.
    var portrait = snapshot.height > snapshot.width;
    var stride = portrait ? snapshot.width : snapshot.height;
    var ids = workspaceIds(snapshot);
    var current = Math.max(0, ids.indexOf(workspace));
    var focus = (snapshot.windows || []).find(function(w) { return w.address === selected && w.workspace === workspace; });
    var centerX = focus ? focus.x + focus.width / 2 : snapshot.width / 2;
    var centerY = focus ? focus.y + focus.height / 2 : snapshot.height / 2;
    var camera = {zoom: zoom,
        x: width / 2 - (portrait ? current * stride + snapshot.width / 2 : centerX) * zoom,
        y: (height + (inset || 0)) / 2 - (portrait ? centerY : current * stride + snapshot.height / 2) * zoom};
    var worldFrames = [], worldRows = [];
    const groups = groupWindows(snapshot);
    ids.forEach(function(id, index) {
        var windows = groups.get(id) || [];
        // Preserve the native positions of offscreen columns, shared rows and
        // floats. Every workspace belongs to the same continuous camera space.
        var left = 0, right = snapshot.width, top = 0, bottom = snapshot.height;
        windows.forEach(function(win) {
            left = Math.min(left, win.x - 12); right = Math.max(right, win.x + win.width + 12);
            top = Math.min(top, win.y - 12); bottom = Math.max(bottom, win.y + win.height + 12);
        });
        var originX = portrait ? index * stride : 0, originY = portrait ? 0 : index * stride;
        worldRows.push({workspace: id, x: portrait ? originX : left, y: portrait ? top : originY,
            width: portrait ? snapshot.width : right - left, height: portrait ? bottom - top : snapshot.height,
            originX: originX, originY: originY});
        windows.forEach(function(win) {
            worldFrames.push({address: win.address, x: originX + win.x, y: originY + win.y, width: win.width, height: win.height});
        });
    });
    function project(rect) {
        return Object.assign({}, rect, {x: camera.x + rect.x * zoom, y: camera.y + rect.y * zoom,
            width: rect.width * zoom, height: rect.height * zoom});
    }
    // An opening empty workspace outside the ribbon still has its own origin;
    // cancelling returns there without adding a visible empty row at either end.
    var bank = snapshot.workspaces || [];
    var origin = Math.max(0, bank.indexOf(snapshot.workspace)) - Math.max(0, bank.indexOf(ids[0]));
    return {frames: worldFrames.map(project), rows: worldRows.map(project), worldFrames: worldFrames,
        worldRows: worldRows, camera: camera,
        originCamera: {zoom: 1, x: portrait ? -origin * stride : 0, y: portrait ? 0 : -origin * stride}};
}

function neighbor(frames, index, dx, dy, preferredX) {
    if (!frames.length) return -1;
    if (index < 0 || index >= frames.length) return 0;
    var from = frames[index], fx = from.x + from.width / 2, fy = from.y + from.height / 2;
    // A centred short row shifts every card sideways. Keep the starting
    // horizontal position until the user deliberately changes columns.
    if (dy && Number.isFinite(preferredX)) fx = preferredX;
    var best = index, score = Infinity;
    frames.forEach(function(frame, i) {
        if (i === index) return;
        // A centred short row can be closer horizontally than the next card
        // in this row. Only consider the requested row in the stacking grid.
        if (from.gridRow !== undefined && frame.gridRow !== from.gridRow + dy) return;
        // Dwindle has no column indices. Cross only a shared edge: a window
        // beside a tall tile is not also its up/down neighbour.
        if (from.gridRow === undefined && (dx
                ? frame.y >= from.y + from.height || from.y >= frame.y + frame.height
                : frame.x >= from.x + from.width || from.x >= frame.x + frame.width)) return;
        var x = frame.x + frame.width / 2 - fx, y = frame.y + frame.height / 2 - fy;
        var forward = x * dx + y * dy, sideways = Math.abs(x * dy - y * dx);
        if (forward <= 1) return;
        // Prefer the nearest facing edge even when a very wide tile has a
        // distant centre. Keep the stable frame order on subpixel ties.
        const gap = dx ? forward - (from.width + frame.width) / 2 : forward - (from.height + frame.height) / 2;
        var candidate = from.gridRow === undefined ? Math.max(0, gap) + sideways : forward + sideways * 2.5;
        if (candidate < score - 0.001) {score = candidate; best = i;}
    });
    return best;
}

// Walk desktops in strip order, retaining the compositor's order inside
// each group. Empty desktops are valid starting points in both directions.
function cycle(snapshot, selected, workspace, backwards) {
    const ids = snapshot.workspaces || [];
    const groups = groupWindows(snapshot);
    const local = groups.get(workspace) || [];
    const index = local.findIndex(w => w.address === selected);
    const step = backwards ? -1 : 1;
    const adjacent = index < 0 ? (backwards ? local.length - 1 : 0) : index + step;
    if (local[adjacent]) return local[adjacent].address;
    const start = ids.indexOf(workspace);
    for (let n = 1; n <= ids.length; ++n) {
        const group = groups.get(ids[(start + n * step + ids.length) % ids.length]);
        if (group?.length) return group[backwards ? group.length - 1 : 0].address;
    }
    return "";
}

function groupWindows(snapshot) {
    const groups = new Map();
    for (const w of snapshot.windows || []) {
        if (!groups.has(w.workspace)) groups.set(w.workspace, []);
        groups.get(w.workspace).push(w);
    }
    return groups;
}

function navigate(snapshot, selected, workspace, direction, frames, preferredX) {
    var windows = snapshot.windows || [];
    if (snapshot.mode === "scrolling") {
        if (direction === "UP") direction = "K";
        else if (direction === "DOWN") direction = "J";
    }
    if (direction === "HOME" || direction === "END") {
        const group = windows.filter(w => w.workspace === workspace);
        const edge = group[direction === "HOME" ? 0 : group.length - 1];
        return {address: edge?.address ?? "", workspace: workspace};
    }
    const desktopStep = direction === "J" || direction === "K";
    if (!desktopStep && !["H", "L", "UP", "DOWN"].includes(direction))
        return {address: selected, workspace: workspace};
    if (snapshot.mode === "stacking" || (snapshot.mode === "tiling" && !desktopStep)) {
        if (desktopStep) {
            var bank = snapshot.workspaces || [workspace], i = bank.indexOf(workspace);
            var destination = bank[i + (direction === "J" ? 1 : -1)];
            if (destination === undefined) return {address:selected, workspace:workspace};
            return {address:windows.find(w => w.workspace === destination)?.address ?? "", workspace:destination};
        }
        const addresses = new Set(windows.filter(w => w.workspace === workspace).map(w => w.address));
        frames = frames.filter(f => addresses.has(f.address));
        var vectors = {H: [-1, 0], L: [1, 0], UP: [0, -1], DOWN: [0, 1]};
        var vector = vectors[direction];
        if (!vector) return {address: selected, workspace: workspace};
        var index = neighbor(frames, frames.findIndex(function(f) { return f.address === selected; }), vector[0], vector[1], preferredX);
        return {address: index < 0 ? "" : frames[index].address, workspace: workspace};
    }
    var chosen = windows.find(function(w) { return w.address === selected; });
    if (desktopStep) {
        var ids = workspaceIds(snapshot);
        var at = ids.indexOf(workspace);
        var next = at + (direction === "J" ? 1 : -1);
        if (next < 0 || next >= ids.length) return {address: selected, workspace: workspace};
        var target = ids[next];
        const column = chosen?.column ?? 0;
        let address = "", distance = Infinity;
        for (const candidate of windows) {
            if (candidate.workspace !== target) continue;
            const delta = Math.abs((candidate.column ?? 0) - column);
            if (delta < distance) {
                address = candidate.address;
                distance = delta;
                if (!delta) break;
            }
        }
        return {address: address, workspace: target};
    }
    var local = windows.filter(function(w) { return w.workspace === workspace; });
    var atWindow = local.findIndex(function(w) { return w.address === selected; });
    var step = direction === "H" ? -1 : 1;
    var nextWindow = atWindow < 0 ? 0 : atWindow + step;
    // H/L navigate columns; shared-column rows do not consume horizontal steps.
    while (chosen && nextWindow >= 0 && nextWindow < local.length
            && !chosen.floating && !local[nextWindow].floating && local[nextWindow].column === chosen.column)
        nextWindow += step;
    return {address: nextWindow >= 0 && nextWindow < local.length ? local[nextWindow].address : selected, workspace: workspace};
}

// Desktop cards share monitor-local coordinates with the compositor hit test.
// Include empty desktops and preserve the order supplied by layouts.lua.
function desktopStrip(snapshot, width, height, selected) {
    var ids = snapshot.workspaces || [], previews = {}, cards = [];
    if (!ids.length) return {cards: cards, previews: previews, bottom: 0};
    var reserve = snapshot.canAdd ? 52 : 0;
    var available = Math.max(1, width - 32 - reserve);
    var top = Math.min(height * .2, snapshot.topInset || 0) + 12;
    var columns = Math.min(ids.length, Math.max(1, Math.floor(available / 88)));
    if (snapshot.dynamicDesktops && ids.length > columns) {
        var focus = Math.max(0,ids.indexOf(selected || snapshot.workspace));
        var start = Math.min(ids.length-columns,Math.max(0,focus-Math.floor(columns/2)));
        ids=ids.slice(start,start+columns);
    }
    var rows = Math.ceil(ids.length / columns);
    var gap = Math.min(10, height * .08 / rows);
    var aspect = Math.max(1.25, Math.min(2, width / height));
    var h = Math.min(108, (available - gap * (columns - 1)) / columns / aspect,
        height * (rows === 1 ? .115 : .24) / rows);
    var w = h * aspect;
    var groups = {};
    (snapshot.windows || []).forEach(function(win) {
        if (!win.minimized) (groups[win.workspace] || (groups[win.workspace] = [])).push(win);
    });
    ids.forEach(function(id, index) {
        var row = Math.floor(index / columns), count = Math.min(columns, ids.length - row * columns);
        var x = (width - reserve - count * (w + gap) + gap) / 2 + index % columns * (w + gap);
        var y = top + row * (h + gap);
        cards.push({workspace:id, merge:(snapshot.mergeTargets || {})[id] || 0, x:x, y:y, width:w, height:h});
        var windows = groups[id] || [];
        var left = 0, right = width, up = 0, bottom = height;
        windows.forEach(function(win) {
            left = Math.min(left, win.x); right = Math.max(right, win.x + win.width);
            up = Math.min(up, win.y); bottom = Math.max(bottom, win.y + win.height);
        });
        var inset = Math.min(6, h * .15);
        var scale = Math.min((w - 2 * inset) / (right - left), (h - 2 * inset) / (bottom - up));
        windows.forEach(function(win) {
            previews[win.address] = {x:x + w / 2 + (win.x - (right + left) / 2) * scale,
                y:y + h / 2 + (win.y - (bottom + up) / 2) * scale,
                width:win.width * scale, height:win.height * scale};
        });
    });
    var last = cards[cards.length - 1], size = Math.min(42, h);
    var addButton = snapshot.canAdd ? {x:last.x + w + 10, y:last.y + (h-size)/2, width:size, height:size} : undefined;
    return {cards: cards, addButton:addButton, previews: previews, bottom: top + rows * (h + gap)};
}

// Older native modules only send the address. Resolve it against the scene
// that the user actually clicked, never solely against the latest snapshot.
function acceptsClick(state, previous) {
    const input = state.input;
    if (!input.address) return state.workspaces.includes(input.workspace);
    const identity = input.identity ?? previous.find(w => w.address === input.address)?.identity;
    return !!identity && state.windows.some(w => w.address === input.address &&
        w.identity === identity && w.workspace === input.workspace);
}

// The native renderer consumes rectangles only. Keep the grid navigation
// metadata and window titles in the shell's snapshot, out of the scene IPC.
function sceneRect(rect) {
    if (!rect) return undefined;
    return {x:rect.x, y:rect.y, width:rect.width, height:rect.height};
}

// Selection alone doesn't change the stacking grid. Reuse its window records
// until a new snapshot, camera projection or desktop strip replaces the inputs.
function sceneWindows(cache, windows, layout, previews) {
    if (cache && cache.windows === windows && cache.layout === layout && cache.previews === previews)
        return cache;
    const frames = new Map(layout.frames.map(f => [f.address, sceneRect(f)]));
    const world = layout.worldFrames === layout.frames ? frames
        : new Map(layout.worldFrames.map(f => [f.address, sceneRect(f)]));
    const items = windows.map(w => ({
        address:w.address, identity:w.identity, workspace:w.workspace, minimized:w.minimized,
        preview: previews[w.address], frame: frames.get(w.address), world: world.get(w.address)
    }));
    return {windows, layout, previews, items};
}
