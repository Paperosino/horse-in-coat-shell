package.path = "shell/assets/hyprland/config/?.lua;" .. package.path
local windows, close = {}, nil
hl = { plugin = { hics_windows = { relation = function(address)
    if address == "dialog" then return "modal", "owner", "a" end
    return "normal"
end } }, on = function(_, callback) close = callback end,
get_window = function() return windows[1] end, get_windows = function() return windows end }
local roles = require("utils.relations")
local function mapped(address, id)
    local w = {address=address, stable_id=id, pid=123, class="Gallery", mapped=true,
        visible=true, workspace={}, focus_history_id=1}
    table.insert(windows, w)
    return w
end
local owner = mapped("owner", "a")
roles.observe(owner)
local second = mapped("second", "b")
assert(not roles.parent(roles.observe(second, false)))
local dialog = mapped("dialog", "c")
dialog.pid = 456
assert(roles.parent(roles.observe(dialog)) == owner)
local viewer = mapped("viewer", "d")
local role = roles.observe(viewer, true)
assert(role.kind == "viewer" and roles.parent(role) == owner)
owner.stable_id = "f"
assert(not roles.parent(role))
close(viewer)
assert(not roles.get(viewer))
viewer.pinned = true
assert(not roles.observe(viewer, true))
print("PASS: independent second window, cross-process modal, viewer, address reuse and PiP")
