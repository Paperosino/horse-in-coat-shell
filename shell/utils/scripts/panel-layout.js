.pragma library

function centeredWidth(width, left, right, gap) {
    return Math.max(0, width - 2 * (Math.max(left, right) + gap));
}

function workspaceIds(offset, count, activeId, occupiedIds, showUnoccupied, hideEmpty) {
    if (hideEmpty) {
        const visible = new Set(occupiedIds.filter(id => id > offset && id <= offset + count));
        if (activeId > 0) visible.add(activeId);
        return [...visible].sort((a,b) => a-b);
    }
    let last = showUnoccupied ? count : Math.max(1, activeId - offset);
    if (!showUnoccupied) {
        for (const id of occupiedIds) {
            if (id > offset && id <= offset + count)
                last = Math.max(last, id - offset);
        }
    }
    last = Math.max(1, Math.min(count, last));
    return Array.from({length: last}, (_, i) => offset + i + 1);
}

var surfaces = ["full","islands","pill","notch","island-top-center"];
var regions = ["left","center","right"];
var defaults = {
    left:["logo","workspaces"], center:["activeWindow"],
    right:["plugins","tray","layoutSwitcher","clock","statusIcons","notifications","power"]
};
var ids = defaults.left.concat(defaults.center, defaults.right, ["tasks"]);

function normalize(input) {
    const seen = new Set(), visibility = {}, slots = {};
    for (const zone of regions) {
        slots[zone] = [];
        const list = input.regions?.[zone];
        for (const id of Array.isArray(list) ? list : []) {
            if (!ids.includes(id) || seen.has(id)) continue;
            slots[zone].push(id);
            seen.add(id);
        }
    }
    for (const zone of regions) {
        for (const id of defaults[zone]) {
            if (!seen.has(id)) slots[zone].push(id);
            visibility[id] = input.visibility?.[id] !== false;
        }
    }
    if (!seen.has("tasks") && input.visibility?.tasks === true) slots.center.push("tasks");
    if (seen.has("tasks") || input.visibility?.tasks === true) visibility.tasks = input.visibility?.tasks !== false;
    return {surface:surfaces.includes(input.surface) ? input.surface : "full",
            regions:slots, visibility,
            autohide:["off","smart","always"].includes(input.autohide) ? input.autohide : "off"};
}

function capture(bar, surface) {
    const slots = {left:[],center:[],right:[]};
    const visibility = {notifications:bar.showNotifications};
    let index=0;
    for (const entry of bar.entries.values) {
        if (entry.id === "spacer") {
            if (entry.enabled && index<2) ++index;
        } else if (ids.includes(entry.id)) {
            slots[regions[index]].push(entry.id);
            visibility[entry.id]=entry.enabled;
        }
    }
    return normalize({surface,regions:slots,visibility,
        autohide:bar.persistent ? "off" : bar.smartHide ? "smart" : "always"});
}

// Page from the outer edge towards the clock. Keep each widget whole unless
// it is wider than a page itself (e.g. a long workspace strip or open tray).
function overflowPages(items, extent, capacity, trailing) {
    if (capacity <= 0 || extent <= capacity) return [{start: 0, size: Math.max(0, capacity)}];
    const pages = [];
    for (let i = 0; i < items.length; i++) {
        const widget = items[trailing ? items.length - 1 - i : i];
        if (widget.width <= 0) continue;
        const start = trailing ? extent - widget.x - widget.width : widget.x;
        const end = start + widget.width;
        const last = pages[pages.length - 1];
        if (last && end - last.start <= capacity) {
            last.size = end - last.start;
            continue;
        }
        pages.push({start, size: Math.min(capacity, widget.width)});
        // Overlap wide strips so an icon crossing a boundary stays reachable.
        const step = Math.max(1, capacity - Math.min(64, capacity / 2));
        for (let pos = start; pos + capacity < end && pages.length < 512;) {
            pos = Math.min(pos + step, end - capacity);
            pages.push({start: pos, size: capacity});
        }
    }
    return pages.length ? pages : [{start: 0, size: capacity}];
}

// Older profiles put the clock among the status widgets. Moving it to
// the midpoint must not carry the rest of the right-hand region with it.
function clockSides(entries, clock) {
    const sides = [[], []];
    if (clock < 0) return sides;
    const first = entries.findIndex(e => e.id === "spacer");
    let last = first;
    for (let i = first + 1; i < entries.length; ++i)
        if (entries[i].id === "spacer") last = i;
    const split = first < 0 ? clock : Math.min(last, Math.max(first, clock));
    entries.forEach((entry, i) => {
        if (entry.id !== "spacer" && entry.id !== "clock")
            sides[i < split ? 0 : 1].push(entry);
    });
    return sides;
}
