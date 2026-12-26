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
