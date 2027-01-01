-- Relations live for one mapped instance. Never infer ownership from a PID alone.
local identity = require("utils.identity")
local roles = {}
local M = {}

function M.get(window)
    local role = window and roles[window.address]
    if role and identity.same(role.id, window.stable_id) then return role end
end

function M.parent(role)
    if not role or not role.address then return end
    local parent = hl.get_window("address:" .. role.address)
    if parent and parent.mapped and identity.same(role.parent_id, parent.stable_id) then return parent end
end

function M.observe(window, viewerHint)
    if not window or not window.mapped then return end
    local manager = hl.plugin.hics_windows
    local kind, address, parentID
    if manager and manager.relation then
        kind, address, parentID = manager.relation(window.address, identity.hex(window.stable_id))
    end
    -- Phantomat pins dialogs to the visible screen. Their protocol parent
    -- still owns them, unlike independent pinned overlays.
    if window.pinned and not address and kind ~= "modal" and kind ~= "child" then return end
    local role = { id = window.stable_id, kind = kind or "normal", address = address, parent_id = parentID }
    roles[window.address] = role
    if address or kind == "modal" or not viewerHint then return role end
    -- Compatibility for parentless viewers. Require a role at map time,
    -- a matching app and process, and an already activated owner.
    if not window.pid or window.pid <= 0 or (window.class or "") == "" then return role end
    local best
    for _, candidate in ipairs(hl.get_windows()) do
        local history = candidate.focus_history_id
        local other = M.get(candidate)
        if candidate ~= window and candidate.mapped and not candidate.hidden and not candidate.pinned
            and candidate.workspace and not candidate.workspace.special and candidate.pid == window.pid
            and candidate.class:lower() == window.class:lower() and (not other or other.kind == "normal")
            and history and history >= 0 then
            local score = history + (candidate.visible and 0 or 100000)
            if not best or score < best then
                best = score
                role.address, role.parent_id, role.kind = candidate.address, candidate.stable_id, "viewer"
            end
        end
    end
    return role
end

hl.on("window.close", function(window)
    if M.get(window) then roles[window.address] = nil end
end)
return M
