-- The hics integration also runs from preserved legacy Hyprland configs.
hl.env("XDG_CURRENT_DESKTOP", "HICS:Hyprland")
hl.env("XDG_SESSION_DESKTOP", "hics")
-- Intentional desktop identity selects the hics Inhibit portal.
hl.config({ misc = { disable_xdg_env_checks = true } })
local json = require("utils.json")
local windowIdentity = require("utils.identity")
local refresh_mode_bindings = function() end
local config_dir = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hics"
local runtime_path = os.getenv("XDG_RUNTIME_DIR") .. "/hics-layouts-" .. os.getenv("HYPRLAND_INSTANCE_SIGNATURE") .. ".json"

local function read(path)
    local file = io.open(path, "r")
    if not file then return {} end
    local ok, value = pcall(json.decode, file:read("*a"))
    file:close()
    return ok and type(value) == "table" and value or {}
end

local function write(path, value)
    local encoded = json.encode(value)
    local staging = path .. ".tmp"
    local file = assert(io.open(staging, "w"))
    local written, write_error = file:write(encoded, "\n")
    local closed, close_error = file:close()
    -- Buffered writes can first fail on close. Never publish a partial file.
    if not written or not closed then
        os.remove(staging)
        error(write_error or close_error or "Could not write " .. path)
    end
    assert(os.rename(staging, path))
end

local function file_exists(path)
    local file = io.open(path, "r")
    if not file then return false end
    file:close()
    return true
end

-- Hyprland can start on its own recovery configuration. Loading hics later
-- misses hyprland.start. A session lock persists even after an explicit stop.
do
    local runtime = os.getenv("XDG_RUNTIME_DIR")
    local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if os.getenv("HYPRSTACK_NESTED") ~= "1"
        and file_exists(runtime .. "/hypr/" .. signature .. "/recoverycfg.lua") then
        local requested = false
        hl.on("config.reloaded", function()
            if requested or file_exists(runtime .. "/hics-session-" .. signature) then return end
            requested = true
            local command = os.getenv("HYPRSTACK_SESSION_COMMAND") or "hics-session"
            hl.exec_cmd(string.format("%q", command) .. " start")
        end)
    end
end

-- Only change hics-owned rules. Session exceptions never enter the saved file.
do
    local rules = {}
    hl.layer_rule({match={namespace="^hyprstack-area-picker$"}, no_screen_share=true, no_anim=true})
    hl.layer_rule({match={namespace="^hics-chalk$"}, no_anim=true})
    function hics_cast_sync(shown)
        local path = config_dir .. "/cast-privacy.json"
        local data = read(path)
        if file_exists(path) and (type(data.enabled) ~= "boolean" or type(data.apps) ~= "table") then
            return false
        end
        local active = {}
        for class, enabled in pairs(data.apps or {}) do
            if enabled and data.enabled and shown ~= class then
                active[class] = true
                if not rules[class] then
                    local literal = class:gsub("([%.%+%(%)%[%]%*%?%$%^%{%}%|\\])", "\\%1")
                    rules[class] = hl.window_rule({match={class="^" .. literal .. "$"}, no_screen_share=true})
                    rules[class]:set_enabled(true)
                elseif not rules[class]:is_enabled() then
                    rules[class]:set_enabled(true)
                end
            end
        end
        for class, handle in pairs(rules) do
            if not active[class] and handle:is_enabled() then handle:set_enabled(false) end
            if handle:is_enabled() ~= (active[class] == true) then return false end
        end
        hics_cast_shown = shown ~= "" and shown or nil
        return true
    end
    hics_cast_sync("")
end

local preferences = read(config_dir .. "/layouts.json")
-- Only mode transitions and explicit settings changes own layouts.json.
-- Atomic replacement on every window event would wake the QML settings
-- helper and native preferences watcher even for a geometry-only change.
local saved_mode, saved_return = preferences.mode, preferences.canvasReturnMode
local function save_preferences(updated)
    if not updated and preferences.mode == saved_mode and preferences.canvasReturnMode == saved_return then return end
    write(config_dir .. "/layouts.json", updated or preferences)
    preferences = updated or preferences
    saved_mode, saved_return = preferences.mode, preferences.canvasReturnMode
end
local requested_mode = preferences.mode or preferences.default_mode or "scrolling"
if requested_mode ~= "tiling" and requested_mode ~= "scrolling" and requested_mode ~= "stacking" and requested_mode ~= "canvas" then requested_mode = "scrolling" end
preferences.mode = requested_mode
local workspace_config = read(config_dir .. "/workspaces.json")
local per_monitor = workspace_config.per_monitor == true
local workspace_count = math.max(1, math.floor(tonumber(workspace_config.count) or 10))
workspace_config.monitor_bases = workspace_config.monitor_bases or {}

local runtime = read(runtime_path)
local records = runtime.windows or runtime
local desktop_orders = runtime.desktopOrders or {}
local manual = runtime.manualDesktops or {}
local launching = {}
local tiled_views = runtime.tiled_views or {}
local canvas_snapshot = runtime.canvas_snapshot or {}
local changing = false
local navigation_since_reload = false
local animation_timer
local overview_active = false
local overview_watchdog
local tiling_preferences = read(config_dir .. "/tiling.json")
tiling_preferences.focusOnHover = tiling_preferences.focusOnHover ~= false
local theme_palette = {}
local border_color_roles = { primary = true, secondary = true, tertiary = true,
    error = true, success = true, onSurface = true, outline = true }
for index = 0, 15 do border_color_roles["term" .. index] = true end
local function valid_border_role(role)
    return type(role) == "string" and (border_color_roles[role]
        or (#role <= 104 and role:match("^palette_%a[%w_]*$")))
end
local function active_border(palette)
    local role = valid_border_role(tiling_preferences.focusBorderColor) and tiling_preferences.focusBorderColor or "primary"
    return "rgba(" .. (palette[role] or palette.primary or "7e9cd8"):gsub("#", "") .. "e6)"
end
local tiled_gaps_in = hl.get_config("general.gaps_in")
local tiled_gaps_out = hl.get_config("general.gaps_out")
local tiled_rounding = math.max(0, math.min(60, math.floor(tonumber(tiling_preferences.windowRounding) or hl.get_config("decoration.rounding"))))
local tiled_border = math.max(0, math.min(10, math.floor(tonumber(tiling_preferences.focusBorderWidth) or hl.get_config("general.border_size"))))
local tiled_no_warps = runtime.tiled_no_warps
local tiled_focus = runtime.tiled_focus
local tiled_resize_on_border = runtime.tiled_resize_on_border
local tiled_border_grab = runtime.tiled_border_grab
if tiled_resize_on_border == nil or preferences.mode == "scrolling" then
    tiled_resize_on_border = hl.get_config("general.resize_on_border")
    tiled_border_grab = hl.get_config("general.extend_border_grab_area")
end
if tiled_no_warps == nil or preferences.mode == "scrolling" then
    tiled_no_warps = hl.get_config("cursor.no_warps")
end
if tiled_focus == nil or preferences.mode == "scrolling" then
    tiled_focus = { follow_mouse = hl.get_config("input.follow_mouse"),
        float_switch_override_focus = hl.get_config("input.float_switch_override_focus"),
        mouse_move_focuses_monitor = hl.get_config("misc.mouse_move_focuses_monitor"),
        focus_on_activate = hl.get_config("misc.focus_on_activate") }
end
if tiled_focus.focus_on_activate == nil then tiled_focus.focus_on_activate = hl.get_config("misc.focus_on_activate") end
local last_rounding, last_border, last_tiling_gaps
local last_gaps_in, last_gaps_out
local touching_tiles_rule
local titlebar_height = 32
local swipe_enabled = true
local pending_pins = {}
local task_targets, minimize_timers = {}, {}
local layouts = { relations = require("utils.relations"), media_sessions = {} }
hyprstack_layouts = layouts

-- Keep rule handles; changing modes never reparses or patches compositor code.
local application_rules = {}
function layouts.refresh_application_rules()
    for _, entry in ipairs(application_rules) do
        entry.handle:set_enabled(entry.mode == "all" or entry.mode == layouts.mode())
    end
end
function layouts.application_rule(mode, spec)
    -- The first parse can precede plugin registration. Its reload restores this effect.
    if not (hl.plugin.hyprbars and hl.plugin.hyprbars.clear_buttons) then spec["hyprbars:no_bar"] = nil end
    local handle = hl.window_rule(spec)
    table.insert(application_rules, {mode = mode, handle = handle})
    handle:set_enabled(mode == "all" or mode == layouts.mode())
    return handle
end

local telegram_classes = "(?i)^(com\\.ayugram\\.desktop|AyugramDesktop|ayugram|org\\.telegram\\.desktop|TelegramDesktop|telegram-desktop)$"
local telegram_class_names = { ["com.ayugram.desktop"] = true, ayugramdesktop = true, ayugram = true,
    ["org.telegram.desktop"] = true, telegramdesktop = true, ["telegram-desktop"] = true }
-- Telegram's viewer has its own toplevel, not a transient parent on Linux.
-- Match the official localized viewer titles, without floating the chat window.
local telegram_media_titles = { "Media viewer", "Просмотр медиа", "Просмотрщик медиа", "Окно просмотра медиа",
    "Медіапереглядач", "Medienbetrachter", "Visor multimedia", "Lecteur multimédia",
    "Visualizzatore multimediale", "Visualizador de Mídia", "Przeglądarka multimediów",
    "Medya görüntüleyici", "媒体查看器", "媒體瀏覽器", "メディアビューア", "미디어 뷰어" }
local telegram_media_names = {}
for _, title in ipairs(telegram_media_titles) do telegram_media_names[title] = true end
-- The default application title is also used by WebApps and other Qt windows.
-- Only explicit video titles can safely request PiP pinning and aspect ratio.
local telegram_auxiliary_titles = { "AyugramDesktop", "AyuGramDesktop", "TelegramDesktop" }
local telegram_auxiliary_names = {}
for _, title in ipairs(telegram_auxiliary_titles) do telegram_auxiliary_names[title] = true end
local telegram_pip_titles = { "Picture-in-Picture", "Picture in picture", "Картинка в картинке" }
local telegram_pip_names = {}
for _, title in ipairs(telegram_pip_titles) do telegram_pip_names[title] = true end

local function telegram_pip(window)
    return telegram_class_names[window.class:lower()]
        and (telegram_pip_names[window.initial_title] or telegram_pip_names[window.title])
end

function layouts.observe_role(window)
    return layouts.relations.observe(window, telegram_media_names[window.initial_title] or telegram_media_names[window.title])
end

local function viewer_window(window)
    if not window or window.pinned then return false end
    local session = layouts.media_sessions[window.address]
    if session and windowIdentity.same(session.id, window.stable_id) then return true end
    local role = layouts.relations.get(window)
    if role and (role.kind == "viewer" or (role.address and (window.fullscreen == 2 or window.fullscreen_client == 2))) then return true end
    -- Legacy parentless Telegram viewer can be the first window on login.
    return telegram_class_names[window.class:lower()]
        and (telegram_media_names[window.initial_title] or telegram_media_names[window.title])
end

local function telegram_auxiliary(window)
    return telegram_class_names[window.class:lower()]
        and (telegram_auxiliary_names[window.initial_title] or telegram_auxiliary_names[window.title])
end

-- Share the shell's opacity preference instead of leaving a hard-coded window
-- opacity behind. Reloads also apply these preferences before the shell starts.
function layouts.effects(options)
    if not options then
        local appearance = read(config_dir .. "/shell.json").appearance or {}
        local transparency = appearance.transparency or {}
        options = { enabled = transparency.enabled == true, opacity = transparency.base or 0.85,
            blur = read(config_dir .. "/effects.json").blur ~= false }
        -- Initial configuration only; the live Effects service owns blur.
        hl.config({ decoration = { blur = { enabled = options.blur ~= false } } })
    end
    local enabled = options.enabled == true
    local opacity = enabled and math.max(0, math.min(1, tonumber(options.opacity) or 0.85)) or 1
    local browsers_and_telegram = "(?i)^(thorium.*|chromium.*|google-chrome.*|firefox|librewolf|zen(-browser)?|com\\.ayugram\\.desktop|AyugramDesktop|org\\.telegram\\.desktop|TelegramDesktop|telegram-desktop)$"
    hl.window_rule({ name = "hyprstack-window-opacity", match = { class = "negative:" .. browsers_and_telegram },
        opacity = string.format("%g override %g override 1.0 override", opacity, opacity), opaque = not enabled })
    hl.window_rule({ name = "hyprstack-opaque-apps", match = { class = browsers_and_telegram },
        opacity = "1.0 override 1.0 override 1.0 override", opaque = true, no_blur = true })
end

local function key(workspace)
    return workspace.id and workspace.id > 0 and tostring(workspace.id) or "name:" .. workspace.name
end

local function monitor_for(monitor)
    if type(monitor) == "string" then return hl.get_monitor(monitor) end
    return monitor or hl.get_active_monitor()
end

function layouts.workspace_base(monitor)
    monitor = monitor_for(monitor)
    if not per_monitor or not monitor then return 0 end
    local base = workspace_config.monitor_bases[monitor.name]
    if base == nil then
        local used = {}
        for _, value in pairs(workspace_config.monitor_bases) do used[value] = true end
        base = 0
        while used[base] do base = base + workspace_count end
        workspace_config.monitor_bases[monitor.name] = base
        write(config_dir .. "/workspaces.json", workspace_config)
    end
    return base
end

-- Numeric shortcuts address positions. Window rules, restoration and overview
-- drags still use physical IDs. Publish the same mapping to the panel.
local save
local desktop_slots = {}
local function update_slots(name, roots)
    desktop_orders[name] = roots
    local base = per_monitor and workspace_config.monitor_bases[name] or 0
    local slots, positions, ordinary = {}, {}, {}
    for _, id in ipairs(roots) do
        if id > 0 and (not per_monitor or id >= 1000000 or (id > base and id <= base + workspace_count)) then
            ordinary[#ordinary+1] = id
        end
    end
    -- In a shared bank, other outputs may own the intervening numbers.
    local shared = {}
    if not per_monitor and #hl.get_monitors() > 1 then
        for i,id in ipairs(ordinary) do shared[i] = id end
        table.sort(shared)
    end
    -- Swap displaced IDs into the vacated slots. A gap or an overflow
    -- desktop must never make two shortcuts resolve to the same window set.
    for index,id in ipairs(ordinary) do
        local number = shared[index] or index
        local native_number = per_monitor and id >= 1000000
            and workspace_count + 1 + (id - 1000000) or id - base
        local native_id = per_monitor and number > workspace_count
            and 1000000 + (number - workspace_count - 1) or base + number
        local previous = positions[id] or native_number
        local displaced = slots[tostring(number)] or native_id
        slots[tostring(previous)], positions[displaced] = displaced, previous
        slots[tostring(number)], positions[id] = id, number
    end
    desktop_slots[name] = slots
end
for name, roots in pairs(desktop_orders) do update_slots(name, roots) end

function layouts.workspace_target(number, monitor)
    local slots = desktop_slots[monitor.name]
    return slots and slots[tostring(number)] or layouts.workspace_base(monitor) + number
end

function layouts.workspace_number(id, monitor)
    for number, target in pairs(desktop_slots[monitor.name] or {}) do
        if target == id then return tonumber(number) end
    end
    return id - layouts.workspace_base(monitor)
end

-- The legacy group bindings select a slot in the current group of ten.
function layouts.group_target(active, range, index)
    local monitor = active.monitor or hl.get_active_monitor()
    local id = layouts.fullscreen_home(active) or active.id
    if not id or not monitor then return end
    if range == "group" and per_monitor then return (index - 1) * 10 + (id - 1) % 10 + 1 end
    local current = layouts.workspace_number(id, monitor)
    local number = range == "group" and (index - 1) * 10 + (current - 1) % 10 + 1
        or math.floor((current - 1) / 10) * 10 + index
    if per_monitor and number > workspace_count then return number end
    return layouts.workspace_target(number, monitor)
end

function layouts.focus(number, monitor)
    if layouts.mode() == "canvas" then return end
    monitor = monitor_for(monitor)
    if not monitor then return end
    if per_monitor and (number < 1 or number > workspace_count) then return end
    layouts.focus_physical(layouts.workspace_target(number, monitor), monitor)
end

function layouts.focus_physical(id, monitor)
    monitor = monitor_for(monitor)
    if not monitor or layouts.mode() == "canvas" then return end
    navigation_since_reload = true
    hl.dispatch(hl.dsp.focus({ monitor = monitor }))
    layouts.focus_id(id, monitor)
end

-- Keep permanent workspace numbers stable. A fullscreen sibling carries
-- its home number in its name, even when the last window left that home.
-- In 0.57 a named workspace has no numeric ID in Lua or hyprctl.
-- Match Hypr.workspaceId for the numeric overview protocol. Resolve the
-- name again on activation and never dispatch a negative relative offset.
function layouts.workspace_id(ws)
    if ws.id then return ws.id end
    local value = 0
    for i = 1, #ws.name do value = (value * 31 + ws.name:byte(i)) % 2147483647 end
    return -1 - value
end

function layouts.fullscreen_home(workspace)
    local home = workspace and (workspace.name or ""):match("^hics%-fullscreen%-(%d+)%-")
    return tonumber(home)
end

function layouts.focus_id(id, monitor)
    if id > 0 then
        hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
        return
    end
    for _, ws in ipairs(hl.get_workspaces()) do
        if layouts.workspace_id(ws) == id and not ws.special and (not monitor or ws.monitor == monitor) then
            hl.dispatch(hl.dsp.focus({ workspace = key(ws) }))
            return
        end
    end
end

local function append_desktop(monitor, roots, free)
    if per_monitor and free >= 1000000 then manual[tostring(free)] = monitor.name end
    roots[#roots+1] = free
    update_slots(monitor.name, roots)
end

function layouts.step(direction, monitor)
    if layouts.mode() == "canvas" then return end
    monitor = monitor_for(monitor)
    if not monitor or not monitor.active_workspace then return end
    local ids, free, roots, _, filled = layouts.desktop_state(monitor)
    local current = layouts.workspace_id(monitor.active_workspace)
    for i, id in ipairs(ids) do
        if id == current then
            local target = ids[i + direction] or (direction > 0 and filled and free or nil)
            if target then
                if free and target == free then
                    append_desktop(monitor, roots, free)
                    save()
                end
                hl.dispatch(hl.dsp.focus({ monitor = monitor }))
                layouts.focus_id(target, monitor)
            end
            return
        end
    end
end

function layouts.mode()
    return preferences.mode
end

function layouts.focus_column(direction)
    if layouts.mode() ~= "scrolling" then return end
    local active = hl.get_active_window()
    local column = active and active.layout and active.layout.column
    if not active or not column then
        if not active then
            layouts.focus_other_monitor(direction)
        else
            -- Floating windows have no column index. Restrict geometric
            -- navigation to this workspace, then use the same monitor edge
            -- handling; Hyprland's generic fallback can cycle the focus.
            local x, y = active.at.x + active.size.x / 2, active.at.y + active.size.y / 2
            local target, distance
            for _, window in ipairs(active.workspace:get_windows()) do
                if window ~= active and window.mapped and not window.hidden then
                    local dx = (window.at.x + window.size.x / 2 - x) * direction
                    local score = dx + math.abs(window.at.y + window.size.y / 2 - y) * 2
                    if dx > 0 and (not distance or score < distance) then target, distance = window, score end
                end
            end
            if target then
                navigation_since_reload = true
                hl.dispatch(hl.dsp.focus({ window = target }))
            else
                layouts.focus_other_monitor(direction)
            end
        end
        return
    end
    -- Geometric focus ignores off-screen columns and can be blocked by a
    -- maximized column. The scrolling layout's indices describe the real order.
    local target, distance
    for _, window in ipairs(active.workspace:get_windows()) do
        local other = window.layout and window.layout.column
        if window.mapped and not window.floating and other then
            local delta = (other.index - column.index) * direction
            if delta > 0 and (not distance or delta < distance) then
                target, distance = window, delta
            end
        end
    end
    navigation_since_reload = true
    if target then
        hl.dispatch(hl.dsp.focus({ window = target }))
    else
        layouts.focus_other_monitor(direction)
    end
end

local batch_dirty
save = function()
    if batch_dirty ~= nil then batch_dirty = true; return end
    save_preferences()
    write(runtime_path, { windows = records, desktopOrders = desktop_orders, desktopSlots = desktop_slots, manualDesktops = manual, tiled_views = tiled_views, canvas_snapshot = canvas_snapshot, tiled_no_warps = tiled_no_warps,
        tiled_resize_on_border = tiled_resize_on_border, tiled_border_grab = tiled_border_grab, tiled_focus = tiled_focus })
end

local function eligible(window)
    return window and window.mapped and not window.pinned and window.workspace and not window.workspace.special
end

-- User-visible special workspaces need the same stacking policy. The private
-- minimize workspaces are storage, not another workspace to migrate.
local function layout_workspace(workspace)
    return workspace and (not workspace.special or not workspace.name:match("^special:hyprstack%-minimized%-"))
end

-- Window roles are independent of decoration policy. Keep the decision tied
-- to the mapped instance, including through mode changes and minimize/restore.
local auxiliary = {}
local function is_auxiliary(window)
    return window and windowIdentity.same(auxiliary[window.address], window.stable_id)
end

local function classify_auxiliary(window)
    if not window or not window.mapped or window.pinned or not window.workspace then return false end
    local role = layouts.relations.get(window) or layouts.observe_role(window)
    local plugin = hl.plugin.hyprbars
    local class, title = (window.class or ""):lower(), window.title or ""
    local helper = (class == "steam" and (title == "Friends" or title == "Friends List"
        or title == "Друзья" or title == "Список друзей" or title == "Friends & Chat" or title == "Друзья и чат"))
        or (class == "portproton" and (title == "Loading" or title == "Загрузка"
        or title == "PortProton is starting" or title == "Запуск PortProton"))
    if not helper and not is_auxiliary(window) and (not role or role.kind == "normal") and not (not hl.plugin.hics_windows and plugin and plugin.animate_window and
        plugin.animate_window(window.address,windowIdentity.hex(window.stable_id),"auxiliary")) then return false end
    auxiliary[window.address] = window.stable_id
    if not window.floating and window.fullscreen == 0 then
        hl.dispatch(hl.dsp.window.float({window=window, action="enable"}))
    end
    return true
end
hl.on("window.close", function(window) auxiliary[window.address] = nil end)

local function stack_eligible(window)
    return window and window.mapped and not window.pinned and not is_auxiliary(window) and layout_workspace(window.workspace)
end

local function record_for(window)
    local record = records[window.address]
    if record and not windowIdentity.same(record.id, window.stable_id) then
        records[window.address] = nil
        record = nil
    end
    return record
end

-- Keep physical IDs stable for rules and minimized windows.
-- A fullscreen child moves with its home, even if that home is temporarily empty.
function layouts.desktop_state(monitor, action, specials)
    local name = monitor.name
    local current = layouts.workspace_id(monitor.active_workspace)
    local used, occupied, parent, roots, families = {}, {}, {}, {}, {}
    for _, ws in ipairs(hl.get_workspaces()) do
        if not ws.special then
            local id = layouts.workspace_id(ws)
            if ws.monitor ~= monitor then used[id] = true
            else parent[id] = layouts.fullscreen_home(ws) end
        end
    end
    for _, w in ipairs(hl.get_windows()) do
        if w.mapped and w.workspace and not w.pinned then
            local record = record_for(w)
            local hidden = record and record.minimized
            local id = hidden and tonumber(hidden.workspace) or (not w.workspace.special and layouts.workspace_id(w.workspace))
            -- Minimize temporarily unpins the surface for private storage.
            -- It still belongs to the output, not the old numbered desktop.
            if id and not (hidden and hidden.pinned) then
                used[id] = true
                if (hidden and hidden.monitor == name) or (not hidden and w.monitor == monitor) then occupied[id] = true end
            end
        end
    end
    for id,request in pairs(launching) do
        if occupied[id] then
            request.timer:set_enabled(false)
            launching[id] = nil
        elseif request.monitor == name then
            occupied[id], used[id] = true, true
        else used[id] = true end
    end
    local function include(id)
        local home = parent[id] or id
        if not families[home] then
            families[home] = {}
            roots[#roots+1] = home
        end
        if id ~= home then table.insert(families[home], id) end
    end
    for id in pairs(occupied) do include(id) end
    if not occupied[current] then include(current) end
    for key,owner in pairs(manual) do
        local id = tonumber(key)
        if owner == name and not occupied[id] and id ~= current and not used[id] then include(id) end
        used[id] = true
    end
    -- Public special cards participate in strip order, but never in the
    -- numbered desktop bank, merge targets or ordinary keyboard stepping.
    for id in pairs(specials or {}) do include(id) end
    local rank = {}
    for i,id in ipairs(desktop_orders[name] or {}) do rank[id] = i end
    table.sort(roots, function(a,b)
        if rank[a] or rank[b] then return (rank[a] or math.huge) < (rank[b] or math.huge) end
        if specials and (specials[a] or specials[b]) then
            if specials[a] and specials[b] then return specials[a] < specials[b] end
            return not specials[a]
        end
        return a < b
    end)
    local base = layouts.workspace_base(monitor)
    local free = base+1
    while families[free] or used[free] do
        free = free+1
        -- Keep extra desktops outside all numeric shortcut banks.
        if per_monitor and free == base+workspace_count+1 then free = 1000000 end
    end
    if action and action.action == "add" then
        manual[tostring(free)], action.workspace = name, free
        if current > 0 then manual[tostring(current)] = name end
        include(free)
        free = nil
        update_slots(name, roots)
        save()
    elseif action and action.action == "reorder" then
        local src, dst
        for i,id in ipairs(roots) do
            if id == (parent[action.source] or action.source) then src = i end
            if id == (parent[action.target] or action.target) then dst = i end
        end
        if src and dst and src ~= dst then
            table.insert(roots, dst, table.remove(roots,src))
            update_slots(name, roots)
            save()
        end
    end
    local ids = {}
    for _,home in ipairs(roots) do
        ids[#ids+1] = home
        table.sort(families[home])
        for _,child in ipairs(families[home]) do ids[#ids+1] = child end
    end
    -- Keep fullscreen children attached. Never merge a home out from under them.
    local destinations, ordinary = {}, {}
    for _,id in ipairs(roots) do
        if not specials or not specials[id] then ordinary[#ordinary+1] = id end
    end
    for i,id in ipairs(ordinary) do
        if id > 0 and not launching[id] and #families[id] == 0 then
            local dst = ordinary[i-1] or ordinary[i+1]
            if dst and dst > 0 then destinations[tostring(id)] = dst end
        end
    end
    return ids, free, roots, destinations, occupied[current], occupied
end

local function geometry(window)
    return { x = window.at.x, y = window.at.y, width = window.size.x, height = window.size.y }
end

local function monitor_size(monitor)
    local width, height = monitor.width, monitor.height
    if monitor.transform % 2 == 1 then width, height = height, width end
    return width / monitor.scale, height / monitor.scale
end

function layouts.focus_other_monitor(direction)
    if layouts.mode() ~= "scrolling" then return end
    local source = hl.get_active_monitor()
    if not source then return end
    local sw, sh = monitor_size(source)
    local sx, sy = source.x + sw / 2, source.y + sh / 2
    local target, distance
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor ~= source and monitor.active_workspace then
            local edge, edge_index
            for _, window in ipairs(monitor.active_workspace:get_windows()) do
                if window.mapped and not window.hidden then
                    local column = window.layout and window.layout.column
                    local index = column and column.index or 0
                    if not edge or index * direction < edge_index * direction then
                        edge, edge_index = window, index
                    end
                end
            end
            if edge then
                local width, height = monitor_size(monitor)
                local x, y = monitor.x + width / 2, monitor.y + height / 2
                local dx = (x - sx) * direction
                local score = math.abs(x - sx) + math.abs(y - sy) * 2
                if dx > 0 and (not distance or score < distance) then target, distance = edge, score end
            end
        end
    end
    -- Only occupied outputs in the requested physical direction are eligible.
    -- At the outer edge the focus stays put, without wrapping around.
    if target then
        navigation_since_reload = true
        hl.dispatch(hl.dsp.focus({ window = target }))
    end
end

local function browser(window)
    local class = window.class:lower()
    return class:find("thorium", 1, true) or class:find("chromium", 1, true)
        or class:find("google-chrome", 1, true) or class == "firefox" or class == "librewolf"
        or class == "zen" or class == "zen-browser"
end

local function default_column_width(window)
    if window.monitor then
        local width, height = monitor_size(window.monitor)
        if height > width then return 0.5 end
    end
    return browser(window) and 1.0 or 0.5
end

local monitor_directions = {}
local browser_classes = "(?i)^(thorium.*|chromium.*|google-chrome.*|firefox|librewolf|zen(-browser)?)$"
function layouts.monitor_directions()
    for _, monitor in ipairs(hl.get_monitors()) do
        local width, height = monitor_size(monitor)
        local direction = height > width and "down" or "right"
        if monitor_directions[monitor.name] ~= direction then
            monitor_directions[monitor.name] = direction
            local selector = "m[" .. monitor.name .. "]s[false]"
            hl.workspace_rule({ workspace = selector, layout_opts = { direction = direction } })
            -- The browser default follows the output, while colresize retains
            -- manually selected fractions and monitor transfers retain size.
            hl.window_rule({ name = "hyprstack-browser-column-" .. monitor.name,
                match = { class = browser_classes, workspace = selector },
                scrolling_width = direction == "down" and 0.5 or 1.0 })
        end
    end
end

local function header_height(window)
    local plugin = hl.plugin.hyprbars
    if plugin and plugin.titlebar_height then
        local height = plugin.titlebar_height(window.address, windowIdentity.hex(window.stable_id))
        if type(height) == "number" then return height end
    end
    -- No titlebar plugin means no server header; never guess from app IDs.
    return 0
end

local function scroll_position(window)
    local layout = window.layout
    if not layout or not layout.column then return {} end
    return { column = layout.column.index, width = layout.column.width, row = layout.index_in_column }
end

local function float(window, enabled)
    hl.dispatch(hl.dsp.window.float({ window = window, action = enabled and "enable" or "disable" }))
end

local function move_to_workspace(window, workspace)
    if window.pinned then
        -- Hyprland can leave a pinned window without a monitor after hot unplug.
        -- Moving it first gives the pin dispatcher a valid monitor again.
        if not window.monitor then
            hl.dispatch(hl.dsp.window.move({ window = window, workspace = workspace, follow = false }))
        end
        hl.dispatch(hl.dsp.window.pin({ window = window, action = "disable" }))
        pending_pins[#pending_pins + 1] = window
    end
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = workspace, follow = false }))
end

local function set_geometry(window, value)
    assert(value.width > 0 and value.height > 0, "Invalid floating geometry for " .. window.title .. ": " .. json.encode(value))
    local plugin = hl.plugin.hyprbars
    if plugin and plugin.animate_window and plugin.animate_window(window.address,
        windowIdentity.hex(window.stable_id), "geometry", value.x, value.y, value.width, value.height) then
        -- setPositionGlobal updates the target but not DefaultFloatingAlgorithm's
        -- lastBox. Commit the same position for native fullscreen restoration.
        if window.floating and window.fullscreen == 0 then
            hl.dispatch(hl.dsp.window.move({ window = window, x = 0, y = 0, relative = true }))
        end
        return
    end
    hl.dispatch(hl.dsp.window.resize({ window = window, x = value.width, y = value.height, relative = false }))
    hl.dispatch(hl.dsp.window.move({ window = window, x = value.x, y = value.y, relative = false }))
end

local function raise(window)
    -- bring_to_top() accepts no window selector in Hyprland 0.56. Passing
    -- {window=...} silently raises the previous focus instead of this window.
    hl.dispatch(hl.dsp.window.alter_zorder({ window = window, mode = "top" }))
end

function layouts.clear_focus()
    local plugin = hl.plugin.hyprbars
    if layouts.mode() == "stacking" and plugin and plugin.clear_focus then plugin.clear_focus() end
end

function layouts.toggle_width()
    if layouts.mode() ~= "scrolling" then return end
    local window = hl.get_active_window()
    local column = window and not window.floating and window.layout and window.layout.column
    if not column or window.fullscreen == 2 then return end
    if window.fullscreen ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
    end
    hl.dispatch(hl.dsp.layout("colresize " .. (column.width >= 0.99 and "0.5" or "1.0")))
    local record = record_for(window)
    if record then record.scroll = scroll_position(window); save() end
end

-- Reservations are per edge, independent of the current window mode.
-- A later layer-shell commit triggers its own work area refresh.
local function work_area(monitor)
    local width, height = monitor_size(monitor)
    local r = monitor.reserved
    return { x = monitor.x + r.left, y = monitor.y + r.top,
        width = width - r.left - r.right, height = height - r.top - r.bottom }
end

local function maximized_geometry(window)
    local bounds = work_area(window.monitor)
    local bar = header_height(window)
    bounds.y, bounds.height = bounds.y + bar, bounds.height - bar
    return bounds
end

local function fit_geometry(window, value, index)
    local bounds = maximized_geometry(window)
    local x, y = bounds.x, bounds.y
    local width, height = math.max(1, bounds.width), math.max(1, bounds.height)
    -- Hidden scrolling windows can briefly report an uninitialised size after
    -- output or workspace changes; never replay that as floating geometry.
    if value and (not value.width or not value.height or value.width <= 0 or value.height <= 0) then
        value = nil
    end
    if not value then
        local offset = (index % 6) * 28
        value = { x = x + width * 0.225 + offset, y = y + height * 0.15 + offset,
            width = width * 0.55, height = height * 0.7 }
    end
    return {
        x = math.floor(math.max(x, math.min(value.x, x + width - math.min(value.width, width)))),
        y = math.floor(math.max(y, math.min(value.y, y + height - math.min(value.height, height)))),
        width = math.max(1, math.floor(math.min(value.width, width))),
        height = math.max(1, math.floor(math.min(value.height, height))),
    }
end

local function capture_views()
    local views = {}
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.active_workspace then
            views[#views + 1] = { monitor = monitor.name, workspace = key(monitor.active_workspace) }
        end
    end
    return views
end

local function without_cursor_warps(action)
    local no_warps = hl.get_config("cursor.no_warps")
    if no_warps then return action() end
    hl.config({ cursor = { no_warps = true } })
    local ok, err = pcall(action)
    hl.config({ cursor = { no_warps = no_warps } })
    if not ok then error(err) end
end

local function restore_focus(active, focused, visible, specials)
    without_cursor_warps(function()
        for _, entry in ipairs(visible) do
            local monitor = hl.get_monitor(entry.monitor)
            if monitor and (not monitor.active_workspace or key(monitor.active_workspace) ~= entry.workspace) then
                local workspace = hl.get_workspace(entry.workspace)
                if workspace then
                    monitor:set_workspace({ workspace = workspace.name })
                else
                    hl.dispatch(hl.dsp.focus({ monitor = monitor }))
                    hl.dispatch(hl.dsp.focus({ workspace = entry.workspace }))
                end
            end
        end
        for _, entry in ipairs(specials or {}) do
            local monitor = hl.get_monitor(entry.monitor)
            if monitor then
                local current = monitor.active_special_workspace
                if (current and current.name or false) ~= entry.workspace then
                    if entry.workspace then monitor:set_special_workspace(entry.workspace)
                    else monitor:set_special_workspace(nil) end
                end
            end
        end
        if focused and focused.name and hl.get_active_monitor() ~= focused then
            hl.dispatch(hl.dsp.focus({ monitor = focused }))
        end
        if active and active.mapped and hl.get_active_window() ~= active then
            hl.dispatch(hl.dsp.focus({ window = active }))
        elseif not active then
            layouts.clear_focus()
        end
    end)
end

local function preserve_focus(action, views)
    local active, focused = hl.get_active_window(), hl.get_active_monitor()
    local visible = views or capture_views()
    local previous = overview_active and active and active.workspace and key(active.workspace)
    local specials = {}
    for _, monitor in ipairs(hl.get_monitors()) do
        specials[#specials + 1] = { monitor = monitor.name,
            workspace = monitor.active_special_workspace and monitor.active_special_workspace.name or false }
    end
    -- Config reloads and layout bookkeeping restore focus internally. Only
    -- explicit navigation should apply the user's usual pointer warp policy.
    without_cursor_warps(function()
        local ok, err = pcall(action)
        -- A drag may move the focused client. Refocusing that client would
        -- switch desktops behind the overview and discard the empty source.
        if previous and active.mapped and active.workspace and key(active.workspace) ~= previous then active = nil end
        restore_focus(active, focused, visible, specials)
        if not ok then error(err) end
    end)
end

local function visual_animation(window, operation, box)
    local plugin = hl.plugin.hyprbars
    local task_operation = operation == "to" or operation == "from" or operation == "busy" or operation == "clear"
    if task_operation and hl.plugin.hics_motion then plugin = hl.plugin.hics_motion end
    if not plugin or not plugin.animate_window then return false end
    if operation ~= "to" and operation ~= "from" then
        return plugin.animate_window(window.address,windowIdentity.hex(window.stable_id),operation,
            box and box.x,box and box.y,box and (box.width or box.w),box and (box.height or box.h),box and box.bar_top)
    end
    local motion = read(config_dir .. "/dock.json")
    local appearance = read(config_dir .. "/shell.json").appearance or {}
    local duration = motion.windowAnimations ~= false and not appearance.reducedMotion and (tonumber(motion.animationDuration) or 420) or 0
    return plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), operation,
        box and box.x, box and box.y, box and (box.width or box.w), box and (box.height or box.h),
        box and box.bar_top, duration, box and box.icon or "", theme_palette.surfaceContainerLow or "211f26", theme_palette.primary or "d0bcff", tonumber(motion.damping) or 0.8)
end

local snap_zones = {
    full={0,0,1,1}, left={0,0,0.5,1}, right={0.5,0,1,1}, top={0,0,1,0.5}, bottom={0,0.5,1,1},
    ["top-left"]={0,0,0.5,0.5}, ["top-right"]={0.5,0,1,0.5},
    ["bottom-left"]={0,0.5,0.5,1}, ["bottom-right"]={0.5,0.5,1,1},
}

-- Split the whole usable rectangle before subtracting each client's own
-- header. Both sides round the same boundary, including on odd-sized outputs.
local function snapped_geometry(window, zone)
    local f = snap_zones[zone]
    if not f then return nil end
    local bounds = work_area(window.monitor)
    local bar = header_height(window)
    local height = bounds.height
    local x1,x2 = math.floor(bounds.width*f[1]+0.5), math.floor(bounds.width*f[3]+0.5)
    local y1,y2 = math.floor(height*f[2]+0.5), math.floor(height*f[4]+0.5)
    if x2 <= x1 or y2-y1 <= bar then return nil end
    return {x=bounds.x+x1, y=bounds.y+y1+bar, width=x2-x1, height=y2-y1-bar}
end

local assist, assistSerial = nil, 0

-- A dismissal from the UI can arrive after a new offer was published.
function layouts.dismiss_snap(serial)
    if assist and assist.serial == serial then assist = nil end
end

local function cancel_snap(window)
    if not assist or (window and (assist.source ~= window.address or not windowIdentity.same(window.stable_id, assist.id))) then return end
    local serial = assist.serial
    assist = nil
    hl.dispatch(hl.dsp.event("hics-snap-cancel:"..serial))
end

local function set_maximized(window, enabled)
    local record = record_for(window) or { id = window.stable_id, workspace = key(window.workspace) }
    records[window.address] = record
    if enabled then
        cancel_snap(window)
        -- Client-side maximize state is independent of the compositor's exclusive
        -- fullscreen layer. All stacking windows share one visual/input Z order.
        record.maximized = record.maximized or { geometry = (record.snapped and record.snapped.geometry) or geometry(window) }
        record.snapped = nil
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 1, action = "set" }))
        local bounds = maximized_geometry(window)
        if bounds.width > 0 and bounds.height > 0 then set_geometry(window, bounds) end
    else
        local normal = record.maximized and record.maximized.geometry
        record.maximized = nil
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
        if normal then set_geometry(window, fit_geometry(window, normal, 0)) end
    end
    -- fullscreen_state intentionally separates maximize from the compositor's
    -- exclusive layer. Re-enable synchronization for subsequent native video
    -- fullscreen requests; setting this property does not change today's state.
    hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "sync_fullscreen", value = "1" }))
    hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "rounding", value = enabled and "0" or "unset" }))
    visual_animation(window, "client-state")
end

function layouts.set_task_targets(monitor, targets, source)
    task_targets[monitor] = task_targets[monitor] or {}
    task_targets[monitor][source or "bar"] = targets
end

local function task_target(window)
    local sources = task_targets[window.monitor.name] or {}
    local dock = read(config_dir .. "/dock.json")
    local id = windowIdentity.hex(window.stable_id)
    local function find(targets)
        for _, target in ipairs(targets or {}) do
            if target.address == window.address and target.id == id then
                return { x = target.x, y = target.y, w = target.w, h = target.h, bar_top = target.barTop, icon = target.icon }
            end
        end
    end
    local target = (dock.enabled == true and find(sources.dock)) or find(sources.bar)
    if target then return target end
    local monitor = window.monitor
    local width, height = monitor_size(monitor)
    return { x = monitor.x + width / 2 - 90,
        y = monitor.y + 8, w = 180, h = 32,
        bar_top = monitor.y + 40 }
end

local function cancel_minimize(window)
    local timer = minimize_timers[window.address]
    if timer then timer:set_enabled(false); minimize_timers[window.address] = nil end
end

local function finish_minimize(window, hidden)
    cancel_minimize(window)
    local record = record_for(window)
    if not window.mapped or not record or record.minimized ~= hidden then return end
    local active = hl.get_active_window()
    move_to_workspace(window, "special:hyprstack-minimized-" .. hidden.monitor)
    visual_animation(window, "workspace-opacity")
    visual_animation(window, "reset", hidden.geometry)
    hidden.animating = nil
    -- Moving a window to its hidden workspace triggers Hyprland's fallback
    -- focus. Keep the user's subsequent click, or leave the desktop unfocused.
    if active and active ~= window and active.mapped then
        hl.dispatch(hl.dsp.focus({ window = active }))
    else
        layouts.clear_focus()
    end
    save()
end

local function stack(workspace, prepared)
    local windows = {}
    -- Capture every column before floating the first window changes its indices.
    for _, window in ipairs(workspace:get_windows()) do
        local monitor = window.monitor
        if stack_eligible(window) and (not window.floating or prepared) and monitor and monitor.width > 0 and monitor.height > 0 then
            local record = record_for(window) or { id = window.stable_id }
            if not prepared and not window.floating then record.scroll = scroll_position(window) end
            record.workspace = key(workspace)
            record.stacked = record.stacked or not window.floating
            records[window.address] = record
            windows[#windows + 1] = window
        end
    end
    for index, window in ipairs(windows) do
        local record = records[window.address]
        local internal, client = window.fullscreen, window.fullscreen_client
        local cached = record.stacking_state
        local normal = cached and cached.geometry or (not record.stacked and geometry(window)) or record.geometry
        if cached and cached.monitor == window.monitor.name and cached.monitor_x then
            normal = { x = normal.x + window.monitor.x - cached.monitor_x,
                y = normal.y + window.monitor.y - cached.monitor_y, width = normal.width, height = normal.height }
        end
        local maximize = cached and cached.maximized or (not cached and (internal == 1 or record.maximized ~= nil))
        record.maximized = nil
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
        float(window, true)
        -- A tiled fullscreen exit can leave a pending synthetic maximize echo.
        -- The stacking controller owns maximize requests after this migration.
        visual_animation(window, "clear-maximize-echo")
        local snapped = not maximize and record.snapped and snapped_geometry(window, record.snapped.zone)
        set_geometry(window, snapped or fit_geometry(window, normal, index - 1))
        if maximize then
            set_maximized(window, true)
        end
        if internal == 2 then
            record.video_fullscreen = true
            hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 2, client = 2, action = "set" }))
        elseif not record.maximized then
            hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
        end
    end
end

local function restore_column_width(window, width)
    -- A workspace override or two mode changes in one dispatch can leave
    -- dwindle active until the compositor commits the new layout.
    local layout = window.layout
    if layout and layout.column and hl.get_active_window() == window then
        hl.dispatch(hl.dsp.layout("colresize " .. tostring(width or default_column_width(window))))
    end
end

local function tile(workspace, prepared)
    local entries = {}
    for _, window in ipairs(workspace:get_windows()) do
        local record = record_for(window)
        if stack_eligible(window) and ((record and record.stacked) or not window.floating) then
            record = record or { id = window.stable_id, scroll = scroll_position(window) }
            if not record.stacked and not prepared then record.scroll = scroll_position(window) end
            records[window.address] = record
            entries[#entries + 1] = { window = window, record = record,
                internal = record.tiled_fullscreen and record.tiled_fullscreen.internal or (window.fullscreen == 2 and 2 or 0),
                client = record.tiled_fullscreen and record.tiled_fullscreen.client or (window.fullscreen == 2 and 2 or 0) }
        end
    end
    table.sort(entries, function(a, b)
        local sa, sb = a.record.scroll or {}, b.record.scroll or {}
        if (sa.column or 100000) ~= (sb.column or 100000) then return (sa.column or 100000) < (sb.column or 100000) end
        if (sa.row or 0) ~= (sb.row or 0) then return (sa.row or 0) < (sb.row or 0) end
        return windowIdentity.less(a.window.stable_id, b.window.stable_id)
    end)
    for _, entry in ipairs(entries) do
        cancel_minimize(entry.window)
        visual_animation(entry.window, "clear")
        if entry.window.floating then
            entry.record.geometry = entry.record.stacking_state and entry.record.stacking_state.geometry
                or (entry.record.maximized and entry.record.maximized.geometry) or geometry(entry.window)
        end
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = entry.window, internal = 0, client = 0, action = "set" }))
        entry.record.maximized, entry.record.tiled_fullscreen = nil, nil
        hl.dispatch(hl.dsp.window.set_prop({ window = entry.window, prop = "rounding", value = "unset" }))
        float(entry.window, true)
    end
    local previous
    for _, entry in ipairs(entries) do
        local window, scroll = entry.window, entry.record.scroll or {}
        if previous then hl.dispatch(hl.dsp.focus({ window = previous })) end
        float(window, false)
        -- A scrolling column always has exactly one full-height window, even
        -- for windows created in stacking mode or previously consumed rows.
        hl.dispatch(hl.dsp.focus({ window = window }))
        restore_column_width(window, scroll.width)
        entry.record.stacked = false
        previous = window
    end
    for _, entry in ipairs(entries) do
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = entry.window,
            internal = entry.internal, client = entry.client, action = "set" }))
        -- The first decoration refresh runs while these windows are floating.
        -- Refresh native state after the column has reclaimed its height;
        -- decoration ownership is decided exclusively by the native policy.
        visual_animation(entry.window, "client-state")
    end
end

local function workspace_animation()
    local scrolling = layouts.mode() == "scrolling"
    local camera = hl.plugin.hyprbars and hl.plugin.hyprbars.workspace_camera
    if camera then
        local vars = require("variables")
        camera("gestures", tonumber(vars.gestureFingers) or 3, tonumber(vars.workspaceSwipeFingers) or 3)
        camera("enable", scrolling)
    end
    hl.animation({ leaf = "workspaces", enabled = scrolling and not camera, speed = 5,
        bezier = "standard", style = "slidevert" })
end

local function settle_animation()
    if animation_timer then animation_timer:set_enabled(false) end
    local camera = hl.plugin.hyprbars and hl.plugin.hyprbars.workspace_camera
    if camera then camera("enable", false) end
    -- Workspace moves are bookkeeping during a mode change. Keep native window
    -- animations enabled, without sliding the temporary workspaces into view.
    hl.animation({ leaf = "workspaces", enabled = false, speed = 5, bezier = "standard", style = "slidevert" })
    animation_timer = hl.timer(function()
        animation_timer = nil
        workspace_animation()
    end, { timeout = 420, type = "oneshot" })
end

local function appearance()
    local rounding = tiled_rounding
    local border = layouts.mode() == "stacking" and 0 or tiled_border
    if rounding ~= last_rounding or border ~= last_border then
        hl.config({ decoration = { rounding = rounding }, general = { border_size = border } })
        last_rounding, last_border = rounding, border
    end
end

local function pointer_focus()
    local scrolling = layouts.mode() == "scrolling"
    local hover = scrolling and tiling_preferences.focusOnHover == true
    -- Scrolling follows the pointer by default; stacking and the optional
    -- click-focus mode keep keyboard focus until a click.
    hl.config({ input = { follow_mouse = hover and 1 or 2,
        float_switch_override_focus = hover and tiled_focus.float_switch_override_focus or 0 },
        misc = { always_follow_on_dnd = false, mouse_move_focuses_monitor = hover and tiled_focus.mouse_move_focuses_monitor or false,
            focus_on_activate = tiled_focus.focus_on_activate } })
    if hl.plugin.hyprbars and hl.plugin.hyprbars.tiling_hover then
        hl.plugin.hyprbars.tiling_hover("focus_on_hover", tiling_preferences.focusOnHover == true)
    end
end

function layouts.tiling(options)
    options = options or tiling_preferences
    local appearance_changed = false
    if options.focusBorderColor ~= nil then
        tiling_preferences.focusBorderColor = valid_border_role(options.focusBorderColor) and options.focusBorderColor or "primary"
        hl.config({ general = { col = { active_border = active_border(theme_palette) } } })
    end
    if options.focusBorderWidth ~= nil then
        tiled_border = math.max(0, math.min(10, math.floor(tonumber(options.focusBorderWidth) or 1)))
        tiling_preferences.focusBorderWidth = tiled_border
        appearance_changed = true
    end
    if options.windowRounding ~= nil then
        tiled_rounding = math.max(0, math.min(60, math.floor(tonumber(options.windowRounding) or 15)))
        tiling_preferences.windowRounding = tiled_rounding
        appearance_changed = true
    end
    if appearance_changed then appearance() end
    if options.focusOnHover ~= nil then tiling_preferences.focusOnHover = options.focusOnHover == true end
    pointer_focus()
    if options.gaps ~= nil then tiling_preferences.gaps = options.gaps ~= false end
    if options.gapsIn ~= nil then
        tiled_gaps_in = math.max(0, math.min(100, math.floor(tonumber(options.gapsIn) or 5)))
        tiling_preferences.gapsIn = tiled_gaps_in
    end
    if options.gapsOut ~= nil then
        tiled_gaps_out = math.max(0, math.min(100, math.floor(tonumber(options.gapsOut) or 10)))
        tiling_preferences.gapsOut = tiled_gaps_out
    end
    if options.autoscroll ~= nil then tiling_preferences.autoscroll = options.autoscroll ~= false end
    if hl.plugin.hyprbars and hl.plugin.hyprbars.autoscroll then
        hl.plugin.hyprbars.autoscroll("enable", tiling_preferences.autoscroll ~= false)
    end
    local enabled = tiling_preferences.gaps ~= false
    local changed = last_tiling_gaps ~= nil and (last_tiling_gaps ~= enabled
        or last_gaps_in ~= tiled_gaps_in or last_gaps_out ~= tiled_gaps_out)
    last_tiling_gaps = enabled
    last_gaps_in, last_gaps_out = tiled_gaps_in, tiled_gaps_out
    -- Lua css_gap accepts a number or a table, unlike legacy config strings.
    hl.config({ general = { gaps_in = enabled and tiled_gaps_in or 0,
        gaps_out = enabled and tiled_gaps_out or 0 } })
    -- The same outer gap applies to every window count and column width.
    local outer = enabled and tiled_gaps_out or 0
    hl.workspace_rule({ workspace = "w[tv1]s[false]", gaps_out = outer })
    hl.workspace_rule({ workspace = "f[1]s[false]", gaps_out = outer })
    -- Separated windows use the global radius. Touching tiles use square
    -- shared edges without shadows; their outer frame clips the outer corners.
    -- Reuse a fixed rule rather than accumulating effects on each setting edit.
    if not touching_tiles_rule then
        touching_tiles_rule = hl.window_rule({ name = "hyprstack-touching-tiles", enabled = not enabled,
            match = { float = false }, rounding = 0, no_shadow = true })
    elseif touching_tiles_rule:is_enabled() == enabled then
        touching_tiles_rule:set_enabled(not enabled)
    end
    if changed and hl.plugin.hyprbars and hl.plugin.hyprbars.tile_frame then
        if hl.plugin.hyprbars.workspace_camera then hl.plugin.hyprbars.workspace_camera("settle") end
        hl.plugin.hyprbars.tile_frame("settle")
    end
end

function layouts.shadows(options)
    options = options or read(config_dir .. "/effects.json")
    local size = math.max(0, math.min(60, math.floor(tonumber(options.shadowSize) or 18)))
    local opacity = math.max(0, math.min(1, tonumber(options.shadowOpacity) or 0.35))
    local color = string.format("rgba(000000%02x)", math.floor(opacity * 255 + 0.5))
    hl.config({ decoration = { shadow = {
        enabled = options.windowShadows ~= false and size > 0 and opacity > 0,
        range = size, render_power = 3,
        color = color, color_inactive = color,
    } } })
end

function layouts.toggle_gaps()
    if layouts.mode() ~= "scrolling" then return end
    tiling_preferences = read(config_dir .. "/tiling.json")
    tiling_preferences.gaps = tiling_preferences.gaps == false
    layouts.tiling(tiling_preferences)
    write(config_dir .. "/tiling.json", tiling_preferences)
end

local script_dir = debug.getinfo(1, "S").source:sub(2):match("(.*/)")
local data_dir = os.getenv("HYPRSTACK_DATA_DIR")
    or (file_exists("/usr/share/hics/native/hics-bars.so") and "/usr/share/hics")
    or ((os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share") .. "/hics")
local plugin_path = os.getenv("HYPRSTACK_TITLEBAR_PLUGIN") or read(config_dir .. "/titlebars.json").path or
    (data_dir .. "/native/hics-bars.so")
do
    local manager = plugin_path:gsub("hics%-bars%.so$", "hics-window-management.so")
    if manager ~= plugin_path and file_exists(manager) then hl.plugin.load(manager) end
end
local plugin_file = io.open(plugin_path, "r")
if plugin_file then plugin_file:close(); hl.plugin.load(plugin_path) end
-- The canvas plugin is loaded through the session (hyprctl plugin load), not
-- here: plugins loaded during config parsing are treated as config-owned and
-- get unloaded/reloaded by the config manager mid-parse, which corrupts the
-- lua state. See hics-session.
local canvas_plugin_path = data_dir .. "/native/libspatialoverview.so"
-- Loading is deferred until the config has been parsed. The plugin requests a
-- reload after registering its effects; the first pass must use core rules only.
local no_titlebar = hl.plugin.hyprbars and hl.plugin.hyprbars.clear_buttons and true or nil

function layouts.theme(palette)
    palette = palette or {}
    theme_palette = palette
    local hex = (palette.outline or "808080"):gsub("#", "")
    local grey = math.floor((tonumber(hex:sub(1,2),16) or 128)*0.2126
        + (tonumber(hex:sub(3,4),16) or 128)*0.7152
        + (tonumber(hex:sub(5,6),16) or 128)*0.0722 + 0.5)
    hl.config({ general = { col = {
        active_border = active_border(palette),
        inactive_border = string.format("rgba(%02x%02x%02xff)", grey, grey, grey),
    } } })
    if not hl.plugin.hyprbars or not hl.plugin.hyprbars.clear_buttons then return end
    if hl.plugin.hyprbars.snap_zones then
        local appearance = read(config_dir .. "/shell.json").appearance or {}
        hl.plugin.hyprbars.snap_zones("theme", palette.primary or "#7e9cd8", palette.surfaceContainerLow or "#1f2335", appearance.reducedMotion == true)
    end
    if hl.plugin.hyprbars.tiling_hover then
        hl.plugin.hyprbars.tiling_hover("theme", palette.primary or "#7e9cd8", palette.surfaceContainerLow or "#1f2335")
    end
    local function color(name, fallback) return "rgb(" .. (palette[name] or fallback):gsub("#", "") .. ")" end
    -- Address and stable ID come from the decoration's owning window, so a
    -- button always acts on that window even when another one has the focus.
    local command = "python3 " .. string.format("%q", script_dir .. "window-action.py") .. " "
    if hl.plugin.hics_windows then hl.plugin.hics_windows.stacking(layouts.mode() == "stacking") end
    hl.config({ plugin = { hyprbars = {
        enabled = layouts.mode() == "stacking", bar_height = titlebar_height,
        bar_color = color("surfaceContainerLow", "2a2a37"), col = { text = color("onSurface", "dcd7ba") },
        inactive_button_color = color("surfaceContainerLow", "2a2a37"),
        bar_text_font = "Noto Sans", bar_text_size = 12, bar_text_weight = 400, bar_text_align = "center",
        bar_padding = 8, bar_button_padding = 4, bar_part_of_window = true,
        bar_buttons_alignment = read(config_dir .. "/window-controls.json").side == "left" and "left" or "right",
        bar_precedence_over_border = true, bar_blur = false, icon_on_hover = false,
        on_double_click = command .. "maximize",
        on_minimize = command .. "minimize",
        on_maximize = command,
    } } })
    hl.window_rule({ name = "hyprstack-active-title", match = { focus = true },
        ["hyprbars:bar_color"] = color("surfaceContainerHigh", "363646"),
        ["hyprbars:title_color"] = color("primary", "7e9cd8") })
    hl.plugin.hyprbars.clear_buttons()
    local controls = { close = "e46876", maximize = "98bb6c", minimize = "e6c384" }
    local button_preferences = read(config_dir .. "/window-controls.json")
    local button_order = type(button_preferences.order) == "table" and button_preferences.order or { "minimize", "maximize", "close" }
    local ordered, seen = {}, {}
    for _, operation in ipairs(button_order) do
        if controls[operation] and not seen[operation] then table.insert(ordered, operation); seen[operation] = true end
    end
    if button_preferences.side ~= "left" then
        local reversed = {}; for i = #ordered, 1, -1 do table.insert(reversed, ordered[i]) end; ordered = reversed
    end
    for _, operation in ipairs(ordered) do
        hl.plugin.hyprbars.add_button({ bg_color = "rgb(" .. controls[operation] .. ")",
            fg_color = "rgb(1f1f28)", size = 26, icon = "hyprstack:" .. operation, action = command .. operation })
    end
    for _, window in ipairs(hl.get_windows()) do
        if window.mapped then visual_animation(window, "decorations") end
    end
end

local function refresh_decorations(animate, keep_appearance)
    layouts.refresh_application_rules()
    local state_home = os.getenv("XDG_STATE_HOME") or os.getenv("HOME") .. "/.local/state"
    layouts.theme(read(state_home .. "/hics/scheme.json").colours)
    local scrolling = layouts.mode() == "scrolling"
    hl.config({ cursor = { no_warps = not scrolling or tiled_no_warps } })
    pointer_focus()
    hl.config({ general = { resize_on_border = not scrolling or tiled_resize_on_border,
        extend_border_grab_area = scrolling and tiled_border_grab or 8 } })
    if scrolling ~= swipe_enabled then
        local vars = require("variables")
        hl.gesture({ fingers = vars.gestureFingers, direction = "horizontal", action = scrolling and "scroll_move" or "unset" })
        hl.gesture({ fingers = vars.workspaceSwipeFingers, direction = "vertical", action = scrolling and "workspace" or "unset" })
        swipe_enabled = scrolling
    end
    -- Border width changes atomically with the layout. There is no interpolated
    -- appearance value, so a per-frame timer only repeats the same settings.
    if not keep_appearance then appearance() end
    local plugin = hl.plugin.hyprbars
    if plugin and plugin.animate_window then
        for _, window in ipairs(hl.get_windows()) do
            local record = record_for(window)
            if record and record.keep_above then
                plugin.animate_window(window.address,windowIdentity.hex(window.stable_id),"keep-above",true)
            end
        end
    end
end

local function change(action, views, transition)
    if changing then return end
    changing = true
    pending_pins = {}
    if transition then settle_animation() end
    local ok, err = pcall(function() preserve_focus(action, views) end)
    -- Pinning assigns the window to its monitor's active workspace. Wait until
    -- all temporary focus changes and monitor views have been restored.
    for _, window in ipairs(pending_pins) do
        if window.mapped then hl.dispatch(hl.dsp.window.pin({ window = window, action = "enable" })) end
    end
    pending_pins = {}
    changing = false
    if not animation_timer then workspace_animation() end
    if transition then refresh_decorations(true) end
    save()
    if not ok then error(err) end
end

function layouts.toggle_floating(window)
    if layouts.mode() == "canvas" then return layouts.canvas_action("fill") end
    window = window or hl.get_active_window()
    if layouts.mode() ~= "scrolling" or not window or not eligible(window) or is_auxiliary(window) then return end
    change(function()
        local record = record_for(window) or { id = window.stable_id }
        records[window.address] = record
        record.stacked = false
        if window.floating then
            record.floating_geometry = geometry(window)
            float(window, false)
            hl.dispatch(hl.dsp.focus({ window = window }))
            restore_column_width(window, (record.scroll or {}).width)
        else
            record.scroll = scroll_position(window)
            float(window, true)
            set_geometry(window, fit_geometry(window, record.floating_geometry, 0))
            raise(window)
        end
        visual_animation(window, "clear-maximize-echo")
        visual_animation(window, "client-state")
    end)
end

local switcher_hold
local switcher_mods = {Alt=true, Super=hics_shortcuts and hics_shortcuts.profile=="macos"}
local switcher_generation = 0

local function release_switcher_map()
    -- A late QML close must not reset shortcut recording, rescue or another
    -- submap that has already taken ownership.
    if hl.get_current_submap() == "hyprstack-switcher" then
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

function layouts.end_switcher(action)
    switcher_hold = nil
    switcher_generation = switcher_generation + 1
    release_switcher_map()
    if action then hl.dispatch(hl.dsp.global("hyprstack:switcher" .. action)) end
end

function layouts.window_cycle(direction)
    if layouts.mode() == "canvas" then return layouts.canvas_action(direction > 0 and "switch next" or "switch prev") end
    if layouts.mode() ~= "stacking" then
        hl.dispatch(hl.dsp.window.cycle_next({ next = direction > 0 }))
        return
    end
    local action = "hyprstack:switcher" .. (direction > 0 and "Next" or "Prev")
    -- Keep the original modifier for the whole gesture. Shift can change
    -- direction without accepting Alt+Tab or a personal Ctrl/Super binding.
    if switcher_hold then
        if not hl.is_key_down(switcher_hold .. "_L") and not hl.is_key_down(switcher_hold .. "_R") then
            layouts.end_switcher("Accept")
            return
        end
    else
        for _, mod in ipairs({"Alt", "Super", "Control", "Shift"}) do
            if switcher_mods[mod] and (hl.is_key_down(mod .. "_L") or hl.is_key_down(mod .. "_R")) then
                switcher_hold = mod
                break
            end
        end
        if not switcher_hold then
            -- A standalone shortcut has no modifier release to wait for.
            hl.dispatch(hl.dsp.global(action))
            hl.dispatch(hl.dsp.global("hyprstack:switcherAccept"))
            return
        end
    end
    switcher_generation = switcher_generation + 1
    local generation = switcher_generation
    hl.dispatch(hl.dsp.submap("hyprstack-switcher"))
    if switcher_generation ~= generation then
        release_switcher_map()
        return
    end
    hl.dispatch(hl.dsp.global(action))
end

local function gather(target)
    local targets = {}
    if per_monitor then
        for _, monitor in ipairs(hl.get_monitors()) do
            if monitor.active_workspace then targets[monitor.name] = monitor.active_workspace end
        end
    end
    local workspaces = {}
    for _, workspace in ipairs(hl.get_workspaces()) do
        if not workspace.special then workspaces[#workspaces + 1] = workspace end
    end
    table.sort(workspaces, function(a, b)
        if a == target then return b ~= target end
        if b == target then return false end
        return a.id < b.id
    end)
    tiled_views = capture_views()
    local windows = {}
    for _, workspace in ipairs(workspaces) do
        for _, window in ipairs(workspace:get_windows()) do
            if window.mapped then
                local record = record_for(window) or { id = window.stable_id }
                local monitor = window.monitor or workspace.monitor or hl.get_active_monitor()
                local destination = targets[monitor and monitor.name] or target
                windows[#windows + 1] = { window = window, workspace = key(destination) }
                local origin = per_monitor and window.pinned and monitor and monitor.active_workspace or workspace
                record.origin = { workspace = key(origin), monitor = monitor and monitor.name }
                if not window.floating then
                    record.scroll = scroll_position(window)
                end
                record.tiled_fullscreen = { internal = window.fullscreen, client = window.fullscreen_client }
                record.workspace = key(destination)
                records[window.address] = record
            end
        end
    end
    -- Snapshot every source before moves change scrolling column indices.
    for _, entry in ipairs(windows) do
        move_to_workspace(entry.window, entry.workspace)
    end
    if not per_monitor then return { target } end
    local result = {}
    for _, workspace in pairs(targets) do result[#result + 1] = workspace end
    return result
end

local function restore()
    local windows = hl.get_windows()
    -- A mode switch is also a recovery point: no window remains in the hidden
    -- minimized workspace after returning to the scrolling layout.
    for _, window in ipairs(windows) do
        local record = record_for(window)
        if record and record.minimized then layouts.restore_window(window, false) end
    end
    for _, window in ipairs(windows) do
        local record = record_for(window)
        if window.mapped and window.workspace and not window.workspace.special and record and record.origin then
            local origin = record.origin
            local monitor, workspace = hl.get_monitor(origin.monitor), hl.get_workspace(origin.workspace)
            if not workspace then
                if monitor then hl.dispatch(hl.dsp.focus({ monitor = monitor })) end
                hl.dispatch(hl.dsp.focus({ workspace = origin.workspace }))
                workspace = hl.get_workspace(origin.workspace)
            end
            if monitor and workspace.monitor ~= monitor then
                hl.dispatch(hl.dsp.workspace.move({ workspace = origin.workspace, monitor = monitor }))
            end
            move_to_workspace(window, origin.workspace)
            record.workspace = origin.workspace
            record.origin = nil
        end
    end
    for _, workspace in ipairs(hl.get_workspaces()) do
        if layout_workspace(workspace) then tile(workspace, true) end
    end
    tiled_views = {}
end

local function remember_window(window)
    local record = record_for(window)
    if not (eligible(window) or stack_eligible(window) or (record and record.minimized)) then return end
    record = record or { id = window.stable_id }
    records[window.address] = record
    local hidden = record.minimized
    local monitor = hidden and hl.get_monitor(hidden.monitor) or window.monitor
    local normal = record.maximized and record.maximized.geometry or (hidden and hidden.geometry) or geometry(window)
    record.stacking_state = { geometry = normal, maximized = record.maximized ~= nil,
        monitor = monitor and monitor.name, monitor_x = monitor and monitor.x, monitor_y = monitor and monitor.y }
end

local function remember_stacking()
    -- Capture floating positions before workspace moves or fullscreen resets
    -- can change them. Tiling has its own independent geometry and fullscreen.
    for _, window in ipairs(hl.get_windows()) do
        remember_window(window)
    end
end

function layouts.move_monitor(direction)
    if layouts.mode() == "canvas" then return layouts.canvas_action("nudge " .. direction) end
    local window = hl.get_active_window()
    local source = window and window.monitor
    if not source or not (eligible(window) or (layouts.mode() == "stacking" and stack_eligible(window))) then return end
    local horizontal = direction == "left" or direction == "right"
    local sign = (direction == "left" or direction == "up") and -1 or 1
    local target, score
    local source_width, source_height = monitor_size(source)
    local center_x = source.x + source_width / 2
    local center_y = source.y + source_height / 2
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor ~= source then
            local width, height = monitor_size(monitor)
            local dx = monitor.x + width / 2 - center_x
            local dy = monitor.y + height / 2 - center_y
            local axis, cross = horizontal and dx or dy, horizontal and dy or dx
            -- A taller display alongside this one is still a side neighbour,
            -- even when its centre is above/below this display's centre.
            local on_side = direction == "right" and monitor.x >= source.x + source_width - 1
                or direction == "left" and monitor.x + width <= source.x + 1
                or direction == "down" and monitor.y >= source.y + source_height - 1
                or direction == "up" and monitor.y + height <= source.y + 1
            if axis * sign > 0 and (layouts.mode() ~= "stacking" or on_side) then
                local distance = math.abs(axis) + math.abs(cross) * 2
                if not score or distance < score then target, score = monitor, distance end
            end
        end
    end
    -- Keep the existing horizontal wrap only for scrolling navigation.
    if not target and horizontal and layouts.mode() ~= "stacking" then
        local extreme
        for _, monitor in ipairs(hl.get_monitors()) do
            if monitor ~= source and (not extreme or monitor.x * sign < extreme) then
                target, extreme = monitor, monitor.x * sign
            end
        end
    end
    if not target or not target.active_workspace then
        if layouts.mode() == "stacking" then
            local record = record_for(window)
            if record and record.maximized then return end
            if record and record.snapped then
                -- With no neighbouring output, move the slot as well as the
                -- window. A later work area change must not undo the shortcut.
                local mirror = {left={"right","left"}, right={"left","right"},
                    up={"bottom","top"}, down={"top","bottom"}}
                local edge = mirror[direction]
                if not edge then return end
                local zone = record.snapped.zone:gsub(edge[1],edge[2])
                if zone == record.snapped.zone then return end
                local slot = snapped_geometry(window, zone)
                if not slot then return end
                record.snapped.zone = zone
                set_geometry(window, slot)
                remember_window(window)
                save()
                return
            end
            local bounds, box = maximized_geometry(window), geometry(window)
            if direction == "left" then box.x = bounds.x
            elseif direction == "right" then box.x = bounds.x + bounds.width - box.width
            elseif direction == "up" then box.y = bounds.y
            elseif direction == "down" then box.y = bounds.y + bounds.height - box.height end
            set_geometry(window, fit_geometry(window, box, 0))
            remember_window(window)
            save()
        end
        return
    end
    local record = record_for(window)
    local column_width = window.layout and window.layout.column and window.layout.column.width
    local placement = layouts.mode() == "stacking" and record and (record.maximized or record.snapped)
    local normal = placement and placement.geometry or geometry(window)
    local translated = { x = normal.x + target.x - source.x, y = normal.y + target.y - source.y,
        width = normal.width, height = normal.height }
    local warp = hl.get_config("cursor.no_warps")
    hl.config({ cursor = { no_warps = true } })
    local ok, err = pcall(function()
        hl.dispatch(hl.dsp.window.move({ window = window, monitor = target, follow = true }))
        if layouts.mode() == "stacking" then
            record = record or { id = window.stable_id }
            records[window.address] = record
            local destination = key(target.active_workspace)
            record.workspace = destination
            record.origin = { workspace = destination, monitor = target.name }
            record.scroll = {}
            if record.maximized then
                record.maximized.geometry = fit_geometry(window, translated, 0)
                set_maximized(window, true)
            elseif record.snapped then
                record.snapped.geometry = fit_geometry(window, translated, 0)
                set_geometry(window, snapped_geometry(window, record.snapped.zone) or record.snapped.geometry)
            else
                set_geometry(window, fit_geometry(window, translated, 0))
            end
            remember_window(window)
            raise(window)
        elseif record then
            record.workspace, record.scroll = key(window.workspace), scroll_position(window)
        end
        hl.dispatch(hl.dsp.focus({ window = window }))
        if layouts.mode() == "scrolling" and column_width then
            restore_column_width(window, column_width)
            if record then record.scroll = scroll_position(window) end
        end
        save()
    end)
    hl.config({ cursor = { no_warps = warp } })
    if not ok then error(err) end
end

local function snap_eligible(window)
    if not stack_eligible(window) or window.fullscreen == 2 then return false end
    -- A minimizing client stays on the source workspace until its animation ends.
    local record = record_for(window)
    return not (record and record.minimized)
end

-- Keep placement authority in the compositor. The picker only sends an
-- opaque generation and the stable ID of a candidate on this workspace.
local function offer_snap(window, zone, zones)
    cancel_snap()
    if preferences.stackSnapAssist == false or zone == "full" then return end
    local mon, ws = window.monitor, window.workspace
    local opposite = {left="right",right="left",top="bottom",bottom="top"}
    -- Prefer a whole half. If a fixed window already occupies part of it,
    -- offer only the remaining quarter, regardless of which window snapped first.
    local half = opposite[zone]
    local slots
    if half == "left" or half == "right" then
        slots = {half, "top-"..half, "bottom-"..half}
    elseif half then
        slots = {half, half.."-left", half.."-right"}
    else
        local row, side = zone:match("^(%a+)%-(%a+)$")
        slots = {row.."-"..opposite[side], opposite[row].."-"..side, opposite[row].."-"..opposite[side]}
    end
    local candidates, occupied = {}, {}
    for _, other in ipairs(hl.get_windows()) do
        if other ~= window and other.workspace == ws and other.monitor == mon and snap_eligible(other) then
            local record = record_for(other)
            local fixed = record and record.snapped and zones[record.snapped.zone]
            if fixed and not record.maximized then
                for _, slot in ipairs(slots) do
                    local box = zones[slot]
                    if box[1]<fixed[3] and fixed[1]<box[3] and box[2]<fixed[4] and fixed[2]<box[4] then occupied[slot]=true end
                end
            else
                candidates[windowIdentity.hex(other.stable_id)] = other.address
            end
        end
    end
    if not next(candidates) then return end
    for _, slot in ipairs(slots) do
        if not occupied[slot] then
            local bounds, f = work_area(mon), zones[slot]
            local h = bounds.height
            local r = mon.reserved
            -- A live focus transformer exports monitor-space pixels into the
            -- standalone thumbnail. Finish the handoff before the first capture.
            local motion = hl.plugin.hics_motion
            if motion and motion.focus_animation then
                motion.focus_animation(window.address, windowIdentity.hex(window.stable_id), "off")
            end
            assistSerial = assistSerial + 1
            assist = {serial=assistSerial, source=window.address, id=window.stable_id, zone=zone,
                monitor=mon.name, workspace=key(ws), candidates=candidates, slot=slot}
            hl.dispatch(hl.dsp.event("hics-snap:"..json.encode({serial=assistSerial, monitor=mon.name,
                workspace=ws.id, workspaceName=ws.name, origin=window.address, source=windowIdentity.hex(window.stable_id), candidates=candidates,
                fraction=f, x=r.left+f[1]*bounds.width, y=r.top+f[2]*h,
                width=(f[3]-f[1])*bounds.width, height=(f[4]-f[2])*h})))
            return
        end
    end
end

function layouts.choose_snap(serial, id)
    local s = assist
    if not s or s.serial ~= serial then return false end
    assist = nil
    local address = s.candidates[id]
    if not address or preferences.stackSnapAssist == false or layouts.mode() ~= "stacking" then return false end
    local source, target = hl.get_window("address:"..s.source), hl.get_window("address:"..address)
    if not snap_eligible(source) or not snap_eligible(target) or not windowIdentity.same(source.stable_id,s.id)
        or not windowIdentity.same(target.stable_id,id) or target.workspace ~= source.workspace
        or key(source.workspace) ~= s.workspace or source.monitor.name ~= s.monitor
        or target.monitor ~= source.monitor or (source.monitor.active_special_workspace or source.monitor.active_workspace) ~= source.workspace then return false end
    local record = record_for(source)
    if not record or not record.snapped or record.snapped.zone ~= s.zone then return false end
    return layouts.snap(address,id,s.slot,s.monitor)
end

-- Placement is independent of activation. A swap in overview must not raise
-- either client, steal focus or start a second snap picker.
local function place_stacking(window, record, zone, normal, box)
    if zone == "full" then
        record.maximized = {geometry=fit_geometry(window, normal, 0)}
        set_maximized(window, true)
        return true
    end
    if zone and not box then return false end
    if record.maximized then
        -- Skip the intermediate restore. The new placement follows below.
        record.maximized = nil
        set_maximized(window, false)
    end
    if zone then
        record.snapped = {geometry=fit_geometry(window, normal, 0), zone=zone}
        hl.dispatch(hl.dsp.window.fullscreen_state({window=window,internal=0,client=0,action="set"}))
        hl.dispatch(hl.dsp.window.set_prop({window=window,prop="rounding",value="0"}))
        set_geometry(window, box)
    else
        if record.snapped then
            record.snapped = nil
            hl.dispatch(hl.dsp.window.set_prop({window=window,prop="rounding",value="unset"}))
        end
        set_geometry(window, fit_geometry(window, box, 0))
    end
    return true
end

function layouts.snap(address, stable_id, zone, monitor_name)
    if layouts.mode() ~= "stacking" then return false end
    local window = hl.get_window("address:" .. address)
    if not snap_eligible(window) or not windowIdentity.same(window.stable_id, stable_id) then return false end
    local monitor = hl.get_monitor(monitor_name)
    if not snap_zones[zone] or not monitor or not monitor.active_workspace then return false end
    local record = record_for(window) or { id=window.stable_id, workspace=key(window.workspace) }
    records[window.address] = record
    local normal = (record.snapped and record.snapped.geometry) or record.drag_origin
        or (record.maximized and record.maximized.geometry) or geometry(window)
    local source = window.monitor
    if source ~= monitor then
        normal={x=normal.x+monitor.x-source.x,y=normal.y+monitor.y-source.y,width=normal.width,height=normal.height}
        hl.dispatch(hl.dsp.window.move({window=window,monitor=monitor,follow=true}))
        record.workspace=key(monitor.active_workspace)
        record.origin={workspace=record.workspace,monitor=monitor.name}
    end
    record.drag_origin=nil
    local box = zone ~= "full" and snapped_geometry(window, zone)
    if not place_stacking(window, record, zone, normal, box) then return false end
    remember_window(window)
    raise(window)
    hl.dispatch(hl.dsp.focus({window=window}))
    save()
    offer_snap(window,zone,snap_zones)
    return true
end

-- A renderer reset may produce no window events. End the shell session too,
-- so its heartbeat and cached selection cannot outlive the native scene.
local function reset_overview()
    local notify = overview_active
    layouts.set_overview(false)
    layouts.overview_scene("reset")
    if notify then hl.dispatch(hl.dsp.global("hyprstack:overviewCancel")) end
end

function layouts.set_overview(active)
    local camera = hl.plugin.hyprbars and hl.plugin.hyprbars.workspace_camera
    if overview_active ~= (active == true) and camera then camera("pause", active == true) end
    overview_active = active == true
    if overview_watchdog then
        overview_watchdog:set_enabled(overview_active)
        return
    end
    if overview_active then
        -- Recover normal navigation if the shell exits while showing overview.
        overview_watchdog = hl.timer(function()
            overview_watchdog = nil
            reset_overview()
        end,
            { timeout = 3000, type = "oneshot" })
    end
end

function layouts.overview_scene(action, value)
    if action == "heartbeat" and overview_active then layouts.set_overview(true) end
    if action == "show" and not overview_active then return end
    local renderer = hl.plugin.hyprbars and hl.plugin.hyprbars.overview_scene
    if not renderer and action == "reset" then return true end
    if not renderer then error("Hyprstack overview requires the current native shell module") end
    return renderer(action, value)
end

-- Snapshot and drop validation must agree on the return desktop of a
-- minimized client. Its live workspace is private compositor storage.
local function overview_workspace(window, hidden, monitor)
    if not hidden then
        local ws = window.workspace
        if not layout_workspace(ws) then return nil end
        return layouts.workspace_id(ws), ws
    end
    if hidden.pinned and monitor.active_workspace then
        local current = monitor.active_workspace
        return layouts.workspace_id(current), current
    end
    local original = tostring(hidden.workspace):match("^name:(special:.*)$")
    if original then
        local ws = {special = true, name = original}
        return layouts.workspace_id(ws), ws
    end
    local ws = monitor.active_workspace
    return tonumber(hidden.workspace) or (ws and layouts.workspace_id(ws)), ws
end

-- Keep scratchpads out of numbered desktop allocation and merging.
-- Resolve the live workspace again before acting on a card from a snapshot.
function layouts.overview_special(monitor, id)
    if not monitor or not id or id >= 0 then return end
    for _, ws in ipairs(hl.get_workspaces()) do
        if ws.special and layout_workspace(ws) and layouts.workspace_id(ws) == id then
            if ws.monitor == monitor then return ws end
            return -- Never recreate a scratchpad that moved to another output.
        end
    end
    -- Hyprland can release an empty special workspace. Its name is still
    -- owned by mapped clients that will return there when restored.
    for _, window in ipairs(hl.get_windows()) do
        local record = window.mapped and record_for(window)
        local hidden = record and record.minimized
        if hidden and hidden.monitor == monitor.name then
            local home, ws = overview_workspace(window, hidden, monitor)
            if home == id and ws and ws.special and layout_workspace(ws) then return ws, true end
        end
    end
end

function layouts.focus_layer(monitor, workspace)
    if not monitor or not layout_workspace(workspace) then return end
    local current = monitor.active_special_workspace
    if workspace.special then
        if not current or current.name ~= workspace.name then
            monitor:set_special_workspace(workspace)
        end
    elseif current then
        monitor:set_special_workspace(nil)
    end
end

-- A click on a pinned window can reassign it to the monitor's base
-- workspace. That bookkeeping must not dismiss the visible special desktop.
function layouts.focus_window_layer(window)
    if not window.pinned then layouts.focus_layer(window.monitor, window.workspace) end
end

-- Hyprland associates each rule with its own exec token and process tree.
-- Only the numeric home is used for temporary fullscreen workspaces.
function layouts.overview_launch(payload)
    local request = json.decode(payload)
    local monitor = hl.get_monitor(request.monitor)
    local id = tonumber(request.workspace)
    if not monitor or not monitor.active_workspace or not id or not request.argv[1] then return false end
    local ids = layouts.desktop_state(monitor)
    local special = layouts.overview_special(monitor, id)
    local found = special ~= nil
    for _,candidate in ipairs(ids) do if candidate == id then found = true end end
    if not found then return false end
    if id < 0 and not special then
        for _,ws in ipairs(hl.get_workspaces()) do
            if ws.monitor == monitor and layouts.workspace_id(ws) == id then id = layouts.fullscreen_home(ws); break end
        end
    end
    if not special and (not id or id < 1) then return false end
    -- hl.exec_cmd accepts a shell string. Encode each individual argument,
    -- including empty strings, as a single literal before crossing that API.
    local function quote(value)
        assert(type(value)=="string" and not value:find("%z"))
        return "'" .. value:gsub("'", "'\\''") .. "'"
    end
    local parts = {}
    for _,arg in ipairs(request.argv) do parts[#parts+1] = quote(arg) end
    local cwd = request.cwd or ""
    local cmd = (cwd ~= "" and "cd -- " .. quote(cwd) .. " && " or "") .. "exec " .. table.concat(parts," ")
    local token = not special and layouts.overview_scene("launchToken",id)
    if type(token) == "string" then
        cmd = "export HL_INITIAL_WORKSPACE_TOKEN=" .. quote(token) .. "; " .. cmd
    end
    hl.exec_cmd(cmd,{workspace=(special and special.name or tostring(id)) .. " silent", no_initial_focus=true})
    if special then return true end
    if launching[id] then launching[id].timer:set_enabled(false) end
    local pending = {monitor=monitor.name}
    launching[id] = pending
    pending.timer = hl.timer(function()
        if launching[id] ~= pending then return end
        launching[id] = nil
        if overview_active then hl.dispatch(hl.dsp.global("hyprstack:overviewPointer")) end
    end,{timeout=60000,type="oneshot"})
    return true
end

function layouts.merge_desktop(monitor, source, destination)
    if not overview_active or changing or not source or not destination then return false end
    local _, _, roots, targets = layouts.desktop_state(monitor)
    if targets[tostring(source)] ~= destination then return false end
    local name, target = monitor.name, tostring(destination)
    local active = layouts.workspace_id(monitor.active_workspace) == source
    local moves = {}
    for _, window in ipairs(hl.get_windows()) do
        local record = record_for(window)
        local hidden = record and record.minimized
        if window.mapped and not window.pinned and window.workspace and
            ((hidden and not hidden.pinned and hidden.monitor == name and tonumber(hidden.workspace) == source) or
            (not hidden and window.monitor == monitor and window.workspace.id == source)) then
            if record and record.fullscreen_space then return false end
            moves[#moves+1] = {window=window, record=record, hidden=hidden}
        end
    end
    local complete = true
    change(function()
        for _,entry in ipairs(moves) do
            local window, record = entry.window, entry.record
            if entry.hidden then
                entry.hidden.workspace = target
                entry.hidden.showDesktop = nil
            elseif window.mapped then
                move_to_workspace(window, target)
            end
            if not entry.hidden and window.mapped and (not window.workspace or window.workspace.id ~= destination) then
                complete = false
            elseif record then
                record.workspace = target
                record.origin = {workspace=target, monitor=name}
                if not entry.hidden and window.mapped then record.scroll = scroll_position(window) end
            end
        end
        if complete then
            manual[tostring(source)] = nil
            manual[target] = name
            for i,id in ipairs(roots) do if id == source then table.remove(roots,i); break end end
            update_slots(name, roots)
        end
    end)
    if complete and active then
        hl.dispatch(hl.dsp.focus({ monitor = monitor }))
        layouts.focus_id(destination, monitor)
    end
    return complete
end

function layouts.overview_snapshot(name)
    local monitor = hl.get_monitor(name)
    if not monitor or not monitor.active_workspace then return json.encode({}) end
    local width, height = monitor_size(monitor)
    local input = json.decode(layouts.overview_scene("input"))
    for _,target in ipairs(input.closeWindows or {}) do
        layouts.overview_close(target.address, target.identity, name, target.workspace)
    end
    if input and input.action == "remove" then
        input.applied = layouts.merge_desktop(monitor,input.source,input.target)
    elseif input and input.action == "drag_drop" then
        local origin
        input.applied, origin = layouts.overview_drag_drop(input.source, input.target, input.workspace, name,
            input.sourceIdentity, input.targetIdentity, input.sourceWorkspace)
        -- Keep an emptied desktop available even when the overview is browsing
        -- a different desktop from the compositor's active one.
        if input.applied and origin and origin > 0 and origin ~= input.workspace and not manual[tostring(origin)] then
            local _, _, _, _, _, filled = layouts.desktop_state(monitor)
            if not filled[origin] then
                manual[tostring(origin)] = name
                save()
            end
        end
    end
    layouts.overview_scene("heartbeat")
    local visible_geometry = json.decode(layouts.overview_scene("geometry"))
    local active = hl.get_active_window()
    local result = { mode = layouts.mode(), monitor = name, x = monitor.x, y = monitor.y,
        width = width, height = height, topInset = monitor.reserved.top, workspace = layouts.workspace_id(monitor.active_workspace),
        workspaces = {}, windows = {},
        renderer = json.decode(layouts.overview_scene("status")),
        input = input }
    local free, roots
    result.canAdd = true
    result.dynamicDesktops = true
    local specials = {}
    local active_special = monitor.active_special_workspace
    for _, window in ipairs(hl.get_windows()) do
        local record = record_for(window)
        local hidden = record and record.minimized
        if window.mapped and window.workspace and not window.pinned
            and ((not hidden and layout_workspace(window.workspace) and window.monitor == monitor)
                or (layouts.mode() == "stacking" and hidden and hidden.monitor == name)) then
            local id, ws = overview_workspace(window, hidden, monitor)
            if ws.special and layout_workspace(ws) then
                specials[id] = ws.name
            end
            local box = hidden and hidden.geometry or visible_geometry[window.address] or geometry(window)
            local scroll = not window.floating and scroll_position(window) or {}
            result.windows[#result.windows + 1] = { address = window.address,
                identity = windowIdentity.hex(window.stable_id), title = window.title,
                appId = window.class, workspace = id,
                minimized = hidden ~= nil, floating = window.floating,
                column = scroll.column, row = scroll.row, columnWidth = scroll.width,
                overviewOrder = windowIdentity.order(record and record.overview_order or window.stable_id),
                extents = visible_geometry[window.address] and visible_geometry[window.address].extents or nil,
                x = box.x - monitor.x, y = box.y - monitor.y,
                width = math.max(1, box.width), height = math.max(1, box.height) }
        end
    end
    result.workspaces, free, roots, result.mergeTargets = layouts.desktop_state(monitor, overview_active and input or nil, specials)
    if active_special then
        local id = layouts.workspace_id(active_special)
        if specials[id] then result.workspace = id end
    end
    table.sort(result.windows, function(a, b)
        if a.workspace ~= b.workspace then return a.workspace < b.workspace end
        if layouts.mode() == "stacking" and a.overviewOrder ~= b.overviewOrder then return a.overviewOrder < b.overviewOrder end
        if (a.column or 100000) ~= (b.column or 100000) then return (a.column or 100000) < (b.column or 100000) end
        if (a.row or 0) ~= (b.row or 0) then return (a.row or 0) < (b.row or 0) end
        return a.identity < b.identity
    end)
    return json.encode(result)
end

-- A native click or keyboard request can arrive after the next move. Validate
-- the workspace that owned the thumbnail, including a minimized return address.
local function overview_client(address, identity, monitor, expected)
    if not monitor or not address or address == "" then return end
    local window = hl.get_window("address:" .. address)
    if not window or not window.mapped or not windowIdentity.same(identity, window.stable_id) then return end
    local record = record_for(window)
    local hidden = record and record.minimized
    if hidden then
        if hidden.monitor ~= monitor.name then return end
    elseif window.monitor ~= monitor then
        return
    end
    if not window.pinned then
        local id = overview_workspace(window, hidden, monitor)
        if not id or (expected ~= nil and id ~= tonumber(expected)) then return end
    end
    return window, hidden
end

function layouts.overview_close(address, identity, name, workspace)
    if not overview_active then return false end
    local window = overview_client(address, identity, hl.get_monitor(name), workspace)
    if not window or window.pinned then return false end
    hl.dispatch(hl.dsp.window.close({ window = window }))
    return true
end

function layouts.overview_activate(address, identity, workspace, name)
    local monitor, id = hl.get_monitor(name), tonumber(workspace)
    if not monitor or not id then return false end
    if address ~= "" then
        local window, hidden = overview_client(address, identity, monitor, id)
        if not window then return false end
        if not hidden then
            layouts.focus_window_layer(window)
            if layouts.mode() == "stacking" then
                if not window.pinned and id > 0 then layouts.focus_id(id, monitor) end
                layouts.action("activate", address, identity)
            else
                hl.dispatch(hl.dsp.focus({ window = window }))
            end
            return true
        end
    end

    -- Selecting a minimized preview is a desktop selection. Never focus its
    -- storage workspace, even while the minimize animation is still running.
    hl.dispatch(hl.dsp.focus({ monitor = monitor }))
    local special, recreate = layouts.overview_special(monitor, id)
    if recreate then
        hl.dispatch(hl.dsp.focus({ workspace = special.name }))
        return true
    end
    layouts.focus_layer(monitor, special or monitor.active_workspace)
    if not special then layouts.focus_id(id, monitor) end
    return true
end

local function window_by_address(addr)
    if not addr or addr == "" then return nil end
    if not addr:match("^address:") then addr = "address:" .. addr end
    return hl.get_window(addr)
end

-- An overview slot belongs to the destination. Each window keeps its own
-- restore rectangle and uses its own decoration height in the other slot.
local function stacking_placement(window, other)
    local record, destination = record_for(window), record_for(other)
    local saved = record and (record.maximized or record.snapped)
    local zone = destination and (destination.maximized and "full" or
        (destination.snapped and destination.snapped.zone))
    local box
    if zone then
        box = snapped_geometry(window, zone)
        if not box then return nil end
    else
        box = geometry(other)
    end
    return {zone=zone, normal=saved and saved.geometry or geometry(window), box=box}
end

function layouts.overview_drag_drop(source_address, target_address, target_workspace, name, source_identity, target_identity, expected_origin)
    if not overview_active then return false end
    local source, target = window_by_address(source_address), window_by_address(target_address)
    local monitor = hl.get_monitor(name)
    if not source or not source.mapped or not monitor or source.pinned then return false end
    local source_record = record_for(source)
    local hidden = source_record and source_record.minimized
    if (hidden and (hidden.pinned or hidden.monitor ~= name)) or (not hidden and source.monitor ~= monitor) then return false end
    if source_identity and not windowIdentity.same(source_identity, source.stable_id) then return false end
    local origin = overview_workspace(source, hidden, monitor)
    if not origin or (expected_origin ~= nil and tonumber(expected_origin) ~= origin) then return false end
    -- An explicit window target that disappeared is not an empty card.
    if target == source or (target_address and target_address ~= "" and not target) then return false end
    if target and (not target.mapped or target.monitor ~= monitor or target.pinned
        or (target_identity and not windowIdentity.same(target_identity, target.stable_id))) then return false end
    local ws_id = tonumber(target_workspace) or (target and target.workspace and target.workspace.id)
    local special = layouts.overview_special(monitor, ws_id)
    if not ws_id or (ws_id < 1 and not special) or ws_id ~= math.floor(ws_id) then return false end
    local destination = special and special.name or tostring(ws_id)
    local base = layouts.workspace_base(monitor)
    local valid_destination = special ~= nil or manual[tostring(ws_id)] == name or (ws_id > base and ws_id <= base + workspace_count)
    if not valid_destination then
        for _, window in ipairs(hl.get_windows()) do
            if window.monitor == monitor and window.workspace and not window.workspace.special and window.workspace.id == ws_id then
                valid_destination = true
                break
            end
        end
    end
    if not valid_destination then return false end
    if target and (not target.workspace or layouts.workspace_id(target.workspace) ~= ws_id) then return false end
    if hidden then
        -- Move the return address only. The compositor keeps the private surface hidden.
        if origin ~= ws_id then source_record.minimized.showDesktop = nil end
        source_record.minimized.workspace = special and key(special) or destination
        source_record.workspace = source_record.minimized.workspace
        source_record.origin = {workspace = source_record.workspace, monitor = name}
        save()
        return true, origin
    end
    local same_workspace = origin == ws_id
    local first, second, retain
    if target and same_workspace and source.floating and target.floating and layouts.mode() == "stacking" then
        if source.fullscreen == 2 or target.fullscreen == 2 then return false end
        first, second = stacking_placement(source, target), stacking_placement(target, source)
        if not first or not second then return false end
    elseif not same_workspace and layouts.mode() == "stacking" and source.floating and source.fullscreen ~= 2
        and source_record and (source_record.maximized or source_record.snapped) then
        retain = stacking_placement(source, source)
        if not retain then return false end
    end
    change(function()
        if not same_workspace then move_to_workspace(source, destination) end
        if target and not source.floating and not target.floating then
            hl.dispatch(hl.dsp.window.swap({ window = source, target = target }))
        elseif first then
            local sr = source_record or {id = source.stable_id}
            local tr = record_for(target) or {id = target.stable_id}
            records[source.address], records[target.address] = sr, tr
            place_stacking(source, sr, first.zone, first.normal, first.box)
            place_stacking(target, tr, second.zone, second.normal, second.box)
            sr.overview_order, tr.overview_order = tr.overview_order or windowIdentity.order(target.stable_id),
                sr.overview_order or windowIdentity.order(source.stable_id)
            remember_window(source)
            remember_window(target)
        elseif retain then
            -- Hyprland can clear the client maximize flag during a workspace
            -- move. Restore the source slot without touching the target.
            place_stacking(source, source_record, retain.zone, retain.normal, retain.box)
            remember_window(source)
        elseif target and source.floating and target.floating and layouts.mode() ~= "stacking" then
            local original = geometry(source)
            set_geometry(source, fit_geometry(source, geometry(target), 0))
            if same_workspace then set_geometry(target, fit_geometry(target, original, 0)) end
        end
        for _, window in ipairs({source, target}) do
            local record = record_for(window)
            if record then
                record.workspace = key(window.workspace)
                record.scroll = scroll_position(window)
                if layouts.mode() == "stacking" then record.origin = {workspace = key(window.workspace), monitor = monitor.name}; record.geometry = geometry(window) end
            end
        end
    end)
    return true, origin
end

function layouts.toggle()
    if preferences.mode == "canvas" then return layouts.set_mode("scrolling") end
    if preferences.mode == "tiling" then return layouts.set_mode("stacking") end
    layouts.end_switcher("Cancel")
    cancel_snap()
    local monitor = hl.get_active_monitor()
    local workspace = monitor and monitor.active_workspace
    if not workspace then return end
    if layouts.mode() == "scrolling" then
        change(function()
            local targets = gather(workspace)
            preferences.mode = "stacking"
            refresh_decorations(false, true)
            for _, target in ipairs(targets) do stack(target, true) end
            for _, special in ipairs(hl.get_workspaces()) do
                if special.special and layout_workspace(special) then stack(special, true) end
            end
        end, nil, true)
    else
        change(function()
            remember_stacking()
            preferences.mode = "scrolling"
            refresh_decorations(false, true)
            restore()
        end, #tiled_views > 0 and tiled_views or nil, true)
    end
end

local function plugin_action(name, value)
    local plugin = hl.plugin.spatialoverview
    if not plugin or not plugin[name] then error("Canvas plugin is unavailable") end
    local action = plugin[name](value)
    if type(action) == "function" then return action() end
    return action
end

function layouts.canvas_action(action)
    if layouts.mode() ~= "canvas" then error("Switch to canvas mode first") end
    if action == "overview" then return plugin_action("overview", "toggle all") end
    return plugin_action("canvas", action)
end

function layouts.canvas_motion(reduced)
    if not hl.plugin.spatialoverview then return end
    hl.plugin.spatialoverview.configure({animation = {enabled = preferences.canvasAnimate ~= false and not reduced, speed = 8.0}})
end

local function configure_canvas()
    if not hl.plugin.spatialoverview then return end
    layouts.canvas_motion((read(config_dir .. "/shell.json").appearance or {}).reducedMotion)
    hl.plugin.spatialoverview.configure({
        distortion = {enabled = false},
        canvas = {enabled = true, desktop_mode = true, persistent = true,
            initial_zoom = preferences.canvasZoom or .72, min_zoom = preferences.canvasMinZoom or .1,
            max_zoom = preferences.canvasMaxZoom or 2.5, zoom_step = preferences.canvasZoomStep or .12,
            auto_float = true, auto_place = true, direct_input = true,
            hover_focus = preferences.canvasHoverFocus == true, space_pan = false, places = false, placement_gap = preferences.canvasGap or 40,
            grid_enabled = preferences.canvasGrid ~= false, grid_style = 1,
            snap_enabled = preferences.canvasSnap == true, grid_size = preferences.canvasSnapSize or 40, snap_size = preferences.canvasSnapSize or 40,
            minimap_enabled = preferences.canvasMinimap ~= false, remember_layout = preferences.canvasRemember ~= false},
        input = {pan_sensitivity = preferences.canvasPanSpeed or 1.0},
        navigator = {accent = "auto", uppercase = false, corner_labels = false},
        chrome_animation = {enabled = false}, parallax = {enabled = false}
    })
    -- A live session may still have the previous native library mapped while
    -- updated shell files are being installed. Enable new options when present.
    local supported, value = pcall(hl.get_config, "plugin.spatialoverview.canvas.sticky_windows")
    if supported and value ~= nil then
        hl.plugin.spatialoverview.configure({canvas = {sticky_windows = preferences.canvasSticky == true}})
    end

end

local sync_pip_memory
function layouts.configure(value)
    local updated, canvas
    for _, key in ipairs({"canvasSticky", "canvasZoom", "canvasMinZoom", "canvasMaxZoom", "canvasZoomStep", "canvasPanSpeed", "canvasGap", "canvasGrid", "canvasSnap", "canvasSnapSize", "canvasMinimap", "canvasRemember", "canvasHoverFocus", "overviewDragMs", "overviewMotionMs", "stackFocusMotion", "stackSnapAssist", "pipRemember", "followWorkspaceMove", "switcherCurrentWorkspace", "canvasAnimate"}) do
        if value[key] ~= nil and value[key] ~= preferences[key] then
            if not updated then
                updated = {}
                for k, v in pairs(preferences) do updated[k] = v end
            end
            updated[key] = value[key]
            if key:match("^canvas") then canvas = true end
        end
    end
    if not updated then return end
    local memory_changed = (updated.pipRemember == false) ~= (preferences.pipRemember == false)
    save_preferences(updated)
    if memory_changed then sync_pip_memory() end
    if preferences.stackSnapAssist == false then cancel_snap() end
    if canvas and layouts.mode() == "canvas" then configure_canvas() end
end

local function canvas_float(window)
    if not window.floating or not window.monitor then return end
    local box = geometry(window)
    if box.width <= 0 or box.height <= 0 then return end
    local area = maximized_geometry(window)
    -- Preserve deliberate offscreen placements. A previously visible window
    -- should still fit if a panel moves or the usable area shrinks.
    box.contained = box.x >= area.x - 1 and box.y >= area.y - 1
        and box.x + box.width <= area.x + area.width + 1
        and box.y + box.height <= area.y + area.height + 1
    box.monitor_x, box.monitor_y = window.monitor.x, window.monitor.y
    return box
end

local function restore_canvas_float(window, saved, record)
    if not saved or not window.monitor or window.fullscreen ~= 0 then return end
    if layouts.mode() == "stacking" and record and (record.maximized or record.snapped) then
        -- Refit once titlebars are enabled again, without an intermediate
        -- move to a stale slot or overwriting the unsnapped rectangle.
        return
    end
    local box = {x=saved.x, y=saved.y, width=saved.width, height=saved.height}
    if saved.monitor_x and saved.monitor_y then
        box.x = box.x + window.monitor.x - saved.monitor_x
        box.y = box.y + window.monitor.y - saved.monitor_y
    end
    if saved.contained then box = fit_geometry(window, box, 0) end
    set_geometry(window, box)
end

local function restore_canvas_workspaces()
    -- Keep workspace IDs independently of the plugin's weak workspace refs.
    -- Native workspace objects can disappear while the shared canvas is active.
    for address, saved in pairs(canvas_snapshot.windows or {}) do
        local window = hl.get_window("address:" .. address)
        if window and window.mapped and windowIdentity.same(window.stable_id, saved.id) then
            if not window.workspace or key(window.workspace) ~= saved.workspace then
                move_to_workspace(window, saved.workspace)
            end
            if window.floating ~= saved.floating then float(window, saved.floating) end
            local record = record_for(window)
            if saved.floating then restore_canvas_float(window, saved.geometry, record) end
            if record then record.workspace = saved.workspace end
        end
    end
end

local function set_native_overview_hooks(enabled)
    local plugin = hl.plugin.hyprbars
    if plugin and plugin.overview_hooks then plugin.overview_hooks(enabled) end
end

function layouts.set_mode(mode, reopen)
    if mode ~= "tiling" and mode ~= "scrolling" and mode ~= "stacking" and mode ~= "canvas" then error("Unknown layout mode") end
    if mode == preferences.mode and not reopen then return true end
    if mode == "canvas" and (not hl.plugin.spatialoverview or (hl.plugin.hyprbars and not hl.plugin.hyprbars.overview_hooks)) then
        error("Canvas plugin is not loaded; install the matching native modules and reload Hyprland")
    end
    layouts.end_switcher("Cancel")
    cancel_snap()
    reset_overview()
    local previous = preferences.mode
    local decorations_ready = false
    local ok, err = pcall(function()
        if previous == "canvas" and mode ~= "canvas" then
            -- Phantomat owns a separate native-layout snapshot. Closing restores
            -- floating state, workspaces, fullscreen and geometry itself.
            changing = true
            hl.plugin.spatialoverview.hyprstack_close()
            preferences.mode = preferences.canvasReturnMode or "scrolling"
            if preferences.mode == "canvas" then preferences.mode = "scrolling" end
            set_native_overview_hooks(true)
            if preferences.mode == "stacking" and mode == "stacking" then
                -- The canvas hides headers. Fit restored floats using the
                -- actual decoration policy of the destination mode.
                refresh_decorations(false)
                decorations_ready = true
            end
            preserve_focus(function()
                restore_canvas_workspaces()
                if preferences.mode == "scrolling" then
                    for _, workspace in ipairs(hl.get_workspaces()) do
                        if not workspace.special then tile(workspace, true) end
                    end
                end
            end, canvas_snapshot.views)
            canvas_snapshot = {}
            changing = false
        end
        if mode == "canvas" then
            if previous ~= "canvas" then
                preferences.canvasReturnMode = previous
                canvas_snapshot = {windows = {}, views = capture_views()}
                for _, window in ipairs(hl.get_windows()) do
                    if eligible(window) then
                        canvas_snapshot.windows[window.address] = {id = window.stable_id, workspace = key(window.workspace),
                            floating = window.floating, geometry = canvas_float(window)}
                    end
                    if eligible(window) and not window.floating then
                        local record = record_for(window) or {id = window.stable_id}
                        record.scroll = scroll_position(window)
                        records[window.address] = record
                    end
                end
            end
            -- Never run the stacking migration: the plugin alone manages its
            -- canvas positions, keeping the underlying layout independent.
            preferences.mode = "canvas"
            changing = true
            settle_animation()
            refresh_decorations(false)
            decorations_ready = true
            configure_canvas()
            set_native_overview_hooks(false)
            plugin_action("overview", "open all")
            changing = false
        elseif mode == "stacking" then
            if preferences.mode ~= "stacking" then
                preferences.mode = "scrolling"
                layouts.toggle()
                -- Hyprland applies general.layout on the next event-loop turn.
                -- Prepare columns while the windows are still floating.
                hl.config({general = {layout = "scrolling"}})
            end
        else
            if preferences.mode == "stacking" then
                hl.config({general = {layout = "scrolling"}})
                layouts.toggle()
            end
            preferences.mode = mode
            hl.config({general = {layout = mode == "tiling" and "dwindle" or "scrolling"}})
        end
    end)
    changing = false
    if not ok then
        if mode == "canvas" then
            hl.plugin.spatialoverview.hyprstack_close()
            set_native_overview_hooks(true)
            preferences.mode = preferences.canvasReturnMode or (previous ~= "canvas" and previous or "scrolling")
        end
        refresh_decorations(false)
        workspace_animation()
        save()
        error(err)
    end
    if not decorations_ready then refresh_decorations(false) end
    if previous == "canvas" and mode == "stacking" then layouts.refresh_maximized_windows() end
    workspace_animation()
    refresh_mode_bindings()
    save()
    return true
end

local function move_to_desktop(window, monitor, id, follow, append_to)
    local target = tostring(id)
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = follow == true }))
    if not window.mapped or not window.workspace or key(window.workspace) ~= target then return end
    if append_to then append_desktop(monitor, append_to, id) end
    local record = record_for(window)
    if record and layouts.mode() == "stacking" then
        record.origin = { workspace = target, monitor = monitor.name }
        record.scroll = {}
        save()
    elseif append_to then save() end
end

function layouts.move_relative(direction)
    if layouts.mode() == "canvas" or (direction ~= 1 and direction ~= -1) then return end
    local window = hl.get_active_window()
    local monitor = window and window.monitor
    local ws = monitor and monitor.active_workspace
    if not ws or window.pinned then return end
    local current = layouts.fullscreen_home(ws) or layouts.workspace_id(ws)
    -- Walk the strip, not the physical workspace numbers. Only ordinary
    -- desktops can receive a window; fullscreen siblings belong to a home.
    local _, free, roots = layouts.desktop_state(monitor)
    for i, id in ipairs(roots) do
        if id == current then
            local j = i + direction
            while roots[j] and roots[j] < 0 do j = j + direction end
            local target = roots[j] or (direction > 0 and free)
            if target then
                move_to_desktop(window, monitor, target, preferences.followWorkspaceMove ~= false,
                    target == free and roots or nil)
            end
            return
        end
    end
end

local function move_window_to_slot(window, number, follow)
    if layouts.mode() == "canvas" then return end
    local monitor = window and window.monitor or hl.get_active_monitor()
    if not window or not monitor or window.pinned or number < 1 then return end
    if per_monitor and number > workspace_count and not (desktop_slots[monitor.name] or {})[tostring(number)] then return end
    move_to_desktop(window, monitor, layouts.workspace_target(number, monitor), follow)
end

function layouts.move(number, follow)
    move_window_to_slot(hl.get_active_window(), number, follow)
end

function layouts.restore_window(window, focus)
    local record = record_for(window)
    if not record or not record.minimized then return end
    local hidden = record.minimized
    cancel_minimize(window)
    local monitor = hl.get_monitor(hidden.monitor) or hl.get_active_monitor()
    -- Only pinned windows follow the current desktop.
    local destination = hidden.pinned and monitor and monitor.active_workspace
    local workspace = destination and key(destination) or tostring(hidden.workspace):gsub("^name:special:", "special:")
    record.minimized = nil
    move_to_workspace(window, workspace)
    local snapped = layouts.mode() == "stacking" and record.snapped and snapped_geometry(window, record.snapped.zone)
    set_geometry(window, snapped or fit_geometry(window, hidden.geometry, 0))
    hl.dispatch(hl.dsp.window.fullscreen_state({ window = window,
        internal = hidden.internal, client = hidden.client, action = "set" }))
    visual_animation(window, "workspace-opacity")
    if layouts.mode() == "stacking" then
        if record.maximized then set_maximized(window, true) end
        visual_animation(window, "from", task_target(window))
        local function finish_restore()
            if not window.mapped or record_for(window) ~= record or record.minimized then return end
            if visual_animation(window, "busy") then
                minimize_timers[window.address] = hl.timer(finish_restore, { timeout = 16, type = "oneshot" })
            else
                visual_animation(window, "clear")
                minimize_timers[window.address] = nil
            end
        end
        finish_restore()
    else
        visual_animation(window, "clear")
    end
    if hidden.pinned then hl.dispatch(hl.dsp.window.pin({ window = window, action = "enable" })) end
    if focus ~= false then
        layouts.focus_window_layer(window)
        raise(window)
        hl.dispatch(hl.dsp.focus({ window = window }))
    end
    save()
end

-- hics windows (settings, logout and other dialogs) are hosted by the
-- long-lived shell process. Never send it SIGKILL for an individual window.
-- Resolve the PID from Hyprland, never from a request supplied by QML.
local function protected_shell_window(window)
    if window.class == "org.hics.Shell" then return true end
    local pid = tonumber(window.pid)
    if not pid or pid < 2 or pid % 1 ~= 0 then return true end
    local file = io.open("/proc/" .. string.format("%.0f", pid) .. "/comm", "r")
    if not file then return true end
    local name = file:read("*l")
    file:close()
    return name == "hics-qs" or name == "quickshell" or name == "hics-shell"
end

function layouts.action(operation, address, stable_id)
    -- Only a shortcut without an explicit target may act on the focused window.
    local window
    if address == nil then
        window = hl.get_active_window()
    else
        if type(address) ~= "string" or not address:match("^0x%x+$") then return end
        window = hl.get_window("address:" .. address)
    end
    if not window or not window.mapped then return end
    if stable_id and not windowIdentity.same(stable_id, window.stable_id) then return end
    if operation == "dock-activate" then
        local record = record_for(window)
        if record and record.minimized then
            layouts.restore_window(window)
        else
            layouts.focus_window_layer(window)
            raise(window)
            hl.dispatch(hl.dsp.focus({ window = window }))
        end
        return
    end
    if operation == "force-quit" then
        if protected_shell_window(window) then
            hl.dispatch(hl.dsp.window.close({ window = window }))
        else
            hl.dispatch(hl.dsp.window.signal({ window = window, signal = 9 }))
        end
        return
    end
    if operation == "close" then
        hl.dispatch(hl.dsp.window.close({ window = window }))
        return
    end
    if operation == "toggle-pin" then
        if window.floating then
            hl.dispatch(hl.dsp.window.pin({ window = window, action = window.pinned and "disable" or "enable" }))
        end
        return
    end
    local destination = type(operation) == "string" and operation:match("^move%-desktop:(%d+)$")
    if destination then
        local number = tonumber(destination)
        if number <= 2147483647 then move_window_to_slot(window, number, preferences.followWorkspaceMove ~= false) end
        return
    end
    if operation == "toggle-floating" then layouts.toggle_floating(window); return end
    if layouts.mode() ~= "stacking" then return end
    local record = record_for(window) or { id = window.stable_id, workspace = key(window.workspace) }
    records[window.address] = record
    -- CSD apps can echo a maximize/unmaximize state after fullscreen exit or
    -- minimize. That delayed state request must not undo a newer minimize.
    -- A hidden client cannot initiate a fresh click on its native titlebar.
    if record.minimized and (operation == "maximize-set" or operation == "maximize-unset") then return end
    if operation == "keep-above" then
        local plugin = hl.plugin.hyprbars
        local enabled = not record.keep_above
        if plugin and plugin.animate_window and plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), "keep-above", enabled) then
            record.keep_above = enabled
            save()
        end
    elseif operation == "fullscreen" then
        hl.dispatch(hl.dsp.window.fullscreen_state({window=window,internal=2,client=2,action="toggle"}))
    elseif operation == "center" or operation == "size-up" or operation == "size-down" or operation == "size-reset" then
        if record.minimized or window.fullscreen == 2 then return end
        local current = geometry(window)
        if record.maximized then
            current = record.maximized.geometry or current
            set_maximized(window, false)
        end
        -- Manual placement releases the slot just like dragging the window
        -- away. Keep its pre-snap size available for the explicit reset.
        if record.snapped then
            record.menu_size = record.snapped.geometry
            record.snapped = nil
            hl.dispatch(hl.dsp.window.set_prop({window=window,prop="rounding",value="unset"}))
        end
        local box
        if operation == "center" then
            local area = maximized_geometry(window)
            box = {x=area.x+(area.width-current.width)/2, y=area.y+(area.height-current.height)/2,
                width=current.width, height=current.height}
        else
            record.menu_size = record.menu_size or current
            local factor = operation == "size-up" and 1.1 or 1/1.1
            local width = operation == "size-reset" and record.menu_size.width or current.width*factor
            local height = operation == "size-reset" and record.menu_size.height or current.height*factor
            if operation == "size-reset" then record.menu_size = nil end
            box = {x=current.x+(current.width-width)/2,y=current.y+(current.height-height)/2,
                width=math.max(100,width),height=math.max(80,height)}
        end
        set_geometry(window,fit_geometry(window,box,0))
        remember_window(window)
        save()
    elseif operation == "restore" or operation == "activate" then
        layouts.action("dock-activate", address, stable_id)
    elseif operation == "task-click" or operation == "task-minimize" then
        local plugin = hl.plugin.hyprbars
        local was_focused = plugin and plugin.task_focused and plugin.task_focused(address, stable_id)
        if was_focused == nil then was_focused = hl.get_active_window() == window end
        if not record.minimized and was_focused then
            layouts.action("minimize", address, stable_id)
        else
            layouts.action("activate", address, stable_id)
        end
    elseif operation == "minimize" and not record.minimized and layout_workspace(window.workspace) then
        local monitor = window.monitor
        local internal, client = window.fullscreen, window.fullscreen_client
        if record.fullscreen_space then
            hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
            layouts.fullscreen_space(window)
        end
        record.minimized = { workspace = key(window.workspace), monitor = monitor.name,
            internal = internal, client = client,
            pinned = window.pinned, geometry = geometry(window), animating = true }
        if window.pinned then hl.dispatch(hl.dsp.window.pin({ window = window, action = "disable" })) end
        -- An ordinary maximized client stays maximized while its image moves.
        -- Clearing client state here can make CSD apps restore their normal size.
        if window.fullscreen ~= 0 then
            hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
        end
        local hidden = record.minimized
        if hl.get_active_window() == window then layouts.clear_focus() end
        visual_animation(window, "to", task_target(window))
        local function await_animation()
            if not window.mapped or record_for(window) ~= record or record.minimized ~= hidden then return end
            if visual_animation(window, "busy") then
                minimize_timers[window.address] = hl.timer(await_animation, { timeout = 16, type = "oneshot" })
            else
                finish_minimize(window, hidden)
            end
        end
        await_animation()
        save()
        return hidden
    elseif operation == "maximize" or operation == "maximize-set" or operation == "maximize-unset" or operation == "maximize-snap" then
        if record.minimized then layouts.restore_window(window) end
        if operation == "maximize-snap" and record.drag_origin then
            record.maximized = { geometry = record.drag_origin }
        end
        record.drag_origin = nil
        set_maximized(window, operation == "maximize-set" or operation == "maximize-snap" or (operation == "maximize" and not record.maximized))
        -- Background clients may send delayed state requests. Geometry/state
        -- updates must not activate them as if a taskbar button was clicked.
        if operation == "maximize" or operation == "maximize-snap" or hl.get_active_window() == window then
            hl.dispatch(hl.dsp.focus({ window = window }))
            raise(window)
        end
        remember_window(window)
        save()
    elseif operation == "resize-start" then
        -- A native border/CSD resize is now a normal window, without first
        -- restoring an old box underneath the compositor's active drag.
        record.maximized, record.video_fullscreen, record.drag_origin, record.snapped = nil, nil, nil, nil
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
        hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "rounding", value = "unset" }))
        visual_animation(window, "clear")
        remember_window(window)
        save()
    elseif operation == "drag-restore" then
        -- Native/client-initiated moves can clear the compositor's client flag
        -- before its first mouse callback. The saved shell state still owns
        -- the normal box; clear it before resize events can re-maximize it.
        if record.maximized then set_maximized(window, false) end
        if record.snapped then
            local normal = record.snapped.geometry
            record.snapped = nil
            hl.dispatch(hl.dsp.window.set_prop({window=window,prop="rounding",value="unset"}))
            set_geometry(window,fit_geometry(window,normal,0))
        end
    elseif operation == "drag-start" then
        record.drag_origin = geometry(window)
    elseif operation == "remember-stacking" then
        record.drag_origin = nil
        remember_window(window)
        save()
    end
    if not record.snapped or record.minimized or window.fullscreen == 2 then cancel_snap(window) end
end

-- Numeric workspace IDs are global in Hyprland. Give each output a stable,
-- disjoint range; the shell and shortcuts present these as local numbers.
local function apply_workspace_bank_rules()
    for name, base in pairs(workspace_config.monitor_bases) do
        for number = 1, workspace_count do
            hl.workspace_rule({ workspace = tostring(base + number), monitor = name,
                persistent = true, default = number == 1 })
        end
    end
end

local function prepare_workspace_banks()
    local views = capture_views()
    if not per_monitor then return views, function() end end
    local remap = {}
    for _, monitor in ipairs(hl.get_monitors()) do layouts.workspace_base(monitor) end
    for _, workspace in ipairs(hl.get_workspaces()) do
        local monitor = workspace.monitor
        if workspace.id and workspace.id > 0 and monitor then
            local base = layouts.workspace_base(monitor)
            if not manual[tostring(workspace.id)] and (workspace.id <= base or workspace.id > base + workspace_count) then
                local owner
                for name, start in pairs(workspace_config.monitor_bases) do
                    if workspace.id > start and workspace.id <= start + workspace_count then owner = name; break end
                end
                -- Keep a disconnected output's bank intact until it returns.
                if not owner or (not workspace_config.initialized and hl.get_monitor(owner)) then
                    remap[key(workspace)] = tostring(base + (workspace.id - 1) % workspace_count + 1)
                end
            end
        end
    end
    for _, view in ipairs(views) do
        local id = tonumber(view.workspace)
        local base = layouts.workspace_base(view.monitor)
        view.workspace = remap[view.workspace] or view.workspace
        if id and not manual[tostring(id)] and (id <= base or id > base + workspace_count) then
            view.workspace = tostring(base + (id - 1) % workspace_count + 1)
        end
    end
    for _, view in ipairs(tiled_views) do view.workspace = remap[view.workspace] or view.workspace end
    local moves = {}
    for _, window in ipairs(hl.get_windows()) do
        if window.mapped and window.workspace and remap[key(window.workspace)] then
            moves[#moves + 1] = { window = window, target = remap[key(window.workspace)] }
        end
    end
    for _, record in pairs(records) do
        record.workspace = remap[record.workspace] or record.workspace
        if record.origin and remap[record.origin.workspace] then
            record.origin.workspace = remap[record.origin.workspace]
        end
    end
    return views, function()
        apply_workspace_bank_rules()
        for _, entry in ipairs(moves) do move_to_workspace(entry.window, entry.target) end
        -- Existing empty workspaces also need their configured output.
        local ids = {}
        for _, workspace in ipairs(hl.get_workspaces()) do
            if workspace.id and workspace.id > 0 then ids[#ids + 1] = workspace.id end
        end
        for _, id in ipairs(ids) do
            local workspace = hl.get_workspace(tostring(id))
            if workspace and workspace.id then
                for name, base in pairs(workspace_config.monitor_bases) do
                    local monitor = hl.get_monitor(name)
                    if monitor and id > base and id <= base + workspace_count
                        and workspace.monitor ~= monitor then
                        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor }))
                    end
                end
            end
        end
        workspace_config.initialized = true
        write(config_dir .. "/workspaces.json", workspace_config)
    end
end

function layouts.enforce_workspace_banks()
    local views, prepare = prepare_workspace_banks()
    change(prepare, views)
end

local function sync_window(window)
    if changing or layouts.mode() == "canvas" or not stack_eligible(window) then return end
    local record = record_for(window)
    if layouts.mode() == "stacking" and (not record or not record.origin) then
        record = record or { id = window.stable_id }
        local monitor = window.monitor or window.workspace.monitor or hl.get_active_monitor()
        record.origin = { workspace = key(window.workspace), monitor = monitor and monitor.name }
        records[window.address] = record
    end
    if layouts.mode() == "scrolling" and not window.floating then
        local scroll = scroll_position(window)
        record = record or { id = window.stable_id }
        records[window.address] = record
        -- The native target is between spaces during move_to_workspace. Its
        -- plugin retains the width; keep the last valid scrolling record here.
        if scroll.width then record.scroll = scroll end
    end
    if record and record.workspace ~= key(window.workspace) then
        record.workspace = key(window.workspace)
    end
    if layouts.mode() == "stacking" and not window.floating then
        change(function() stack(window.workspace) end)
    elseif layouts.mode() == "scrolling" and record and record.stacked then
        change(function() tile(window.workspace) end)
    end
end

local function place_telegram_webview(window)
    if layouts.mode() == "canvas" then return end
    if not window or not window.mapped or not telegram_class_names[window.class:lower()] then return end
    local record = record_for(window)
    if record and record.webview then return end
    local plugin = hl.plugin.hyprbars
    if not plugin or not plugin.animate_window then return end
    local parent_address = plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), "telegram-webview-parent")
    if not parent_address then return end
    local parent
    for _, candidate in ipairs(hl.get_windows()) do
        if candidate.address == parent_address and telegram_class_names[candidate.class:lower()] then
            parent = candidate
            break
        end
    end
    if not parent or not parent.monitor then return end
    -- The helper has a different app ID and an initially empty title. It is
    -- still an auxiliary window, even before its bot supplies a title.
    record = record or { id = window.stable_id }
    record.webview, record.stacked, record.maximized = true, false, nil
    records[window.address] = record
    if not window.floating then float(window, true) end
    if window.workspace ~= parent.workspace then move_to_workspace(window, key(parent.workspace)) end
    local box = geometry(window)
    local width, height = monitor_size(parent.monitor)
    box.width = math.min(box.width, math.floor(width * 0.82))
    box.height = math.min(box.height, math.floor(height * 0.82))
    set_geometry(window, box)
    plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), "center", true)
    if record.origin then record.origin = { workspace = key(window.workspace), monitor = window.monitor.name } end
    save()
end

local media_placing = {}
local function place_viewer(window)
    if layouts.mode() == "canvas" then return end
    if not window or not window.mapped or not viewer_window(window) then return end
    if media_placing[window.address] then return end
    local session = layouts.media_sessions[window.address]
    if session and session.viewer == window then
        -- A title or client-state notification is not an activation.
        if session.suspended or hl.get_active_window() ~= window then return end
    end
    media_placing[window.address] = true
    local parent = layouts.relations.parent(layouts.relations.get(window))
    if not session then
        layouts.media_sessions[window.address] = { viewer = window, id = window.stable_id,
            parent_address = parent and parent.address, parent_id = parent and parent.stable_id }
    end
    -- Telegram opens its ordinary viewer with showMaximized(), which would
    -- otherwise hide the chat under Hyprland's exclusive maximize state.
    -- Actual video fullscreen is independent and remains available.
    if telegram_class_names[window.class:lower()] and (window.fullscreen == 1 or window.fullscreen_client == 1) then
        hl.dispatch(hl.dsp.window.fullscreen_state({ window = window, internal = 0, client = 0, action = "set" }))
    end
    if not window.floating and window.fullscreen == 0 then float(window, true) end
    local record = record_for(window)
    if record then record.stacked, record.maximized = false, nil end
    if parent and not parent.hidden and parent.workspace and not parent.workspace.special then
        if not session and window.workspace ~= parent.workspace then move_to_workspace(window, key(parent.workspace)) end
        -- Fullscreen/maximized playback keeps the client's requested mode.
        -- Windowed media stays on the originating chat's output, centered in
        -- its work area even when the chat's scrolling column is offscreen.
        if window.fullscreen == 0 and window.fullscreen_client == 0 and not telegram_pip(window) then
            local box = geometry(window)
            local width, height = monitor_size(parent.monitor)
            -- A maximized first map or a recreated Qt handle can carry the
            -- output-sized geometry. Leave some chat visible around it.
            box.width = math.min(box.width, math.floor(width * 0.82))
            box.height = math.min(box.height, math.floor(height * 0.82))
            box.x = parent.monitor.x + (width - box.width) / 2
            box.y = parent.monitor.y + (height - box.height) / 2
            set_geometry(window, fit_geometry(window, box, 0))
            local plugin = hl.plugin.hyprbars
            if plugin and plugin.animate_window then
                plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), "center", true)
            end
        end
    end
    visual_animation(window, "client-state")
    if hl.get_active_window() == window then raise(window) end
    media_placing[window.address] = nil
end

local function schedule_viewer(window)
    if not window or not viewer_window(window) then return end
    hl.timer(function()
        if window.mapped then place_viewer(window) end
    end, { timeout = 1, type = "oneshot" })
end

local function schedule_float_center(window)
    -- Capture floating state before stacking converts an ordinary new tile.
    -- Placement runs once after mapping; later drags and resizes stay intact.
    if layouts.mode() == "canvas" or not window.floating or viewer_window(window) or window.pinned then return end
    hl.timer(function()
        local plugin = hl.plugin.hyprbars
        if window.mapped and window.floating and plugin and plugin.animate_window then
            local record = record_for(window)
            local placed = plugin.animate_window(window.address, windowIdentity.hex(window.stable_id), "center",
                telegram_auxiliary(window) or (record and record.webview) or false)
            -- A parentless Qt window can first map on the focused output.
            -- Stacking must remember its originating application's workspace
            -- after placement, so switching back to tiles keeps them together.
            local record = placed and record_for(window)
            if record and record.origin and window.workspace and window.monitor then
                record.origin = { workspace = key(window.workspace), monitor = window.monitor.name }
                save()
            end
        end
    end, { timeout = 1, type = "oneshot" })
end

hl.config({ general = { layout = (preferences.mode == "tiling" or (preferences.mode == "canvas" and preferences.canvasReturnMode == "tiling")) and "dwindle" or "scrolling" }, scrolling = { fullscreen_on_one_column = false, column_width = 0.5 } })
hl.window_rule({ name = "hyprstack-default-column", match = {
    class = "negative:(?i)^(thorium.*|chromium.*|google-chrome.*|firefox|librewolf|zen(-browser)?)$"
}, scrolling_width = 0.5 })
-- Apply width before mapping: resizing an already opened browser would start
-- a second camera/size animation. Manually selected column widths are retained.
hl.window_rule({ name = "hyprstack-browser-column", match = {
    class = "(?i)^(thorium.*|chromium.*|google-chrome.*|firefox|librewolf|zen(-browser)?)$"
}, scrolling_width = 1.0 })
layouts.monitor_directions()
hl.on("monitor.added", layouts.monitor_directions)
-- KDE Connect's presenter is a transparent, input-less QQuickView. A real
-- fullscreen transition would move it away from the slides it points at.
hl.window_rule({name = "hics-kdeconnect-presenter", match = {
    class = "^(org[.]kde[.]kdeconnect[.]daemon|kdeconnectd)$",
    initial_title = "^(KDE Connect Daemon|Фоновая служба KDE Connect|Служба KDE Connect|Демон KDE Connect|kdeconnect[.]daemon|)$"
}, float = true, pin = true, no_initial_focus = true, no_focus = true,
    suppress_event = "fullscreen maximize", size = "(monitor_w) (monitor_h)", move = "0 0",
    no_blur = true, no_shadow = true, border_size = 0, rounding = 0, ["hyprbars:no_bar"] = no_titlebar })


hl.window_rule({ name = "hyprstack-no-telegram-activation", match = {
    class = "(?i)^.*(telegram|ayugram).*$"
}, suppress_event = "activate activatefocus", focus_on_activate = false })
hl.window_rule({ name = "hyprstack-telegram-media", match = {
    class = telegram_classes, initial_title = "(?i)^(" .. table.concat(telegram_media_titles, "|") .. ")$"
}, float = true, center = true, suppress_event = "maximize", ["hyprbars:no_bar"] = no_titlebar })
hl.window_rule({ name = "hyprstack-telegram-media-state", match = {
    class = telegram_classes, title = "(?i)^(" .. table.concat(telegram_media_titles, "|") .. ")$"
}, suppress_event = "maximize", ["hyprbars:no_bar"] = no_titlebar })
hl.window_rule({ name = "hyprstack-telegram-pip", match = {
    class = telegram_classes, initial_title = "(?i)^(" .. table.concat(telegram_pip_titles, "|") .. ")$"
}, float = true, keep_aspect_ratio = true, pin = true, no_initial_focus = true,
    suppress_event = "maximize", ["hyprbars:no_bar"] = no_titlebar })
hl.window_rule({ name = "hyprstack-telegram-auxiliary", match = {
    class = telegram_classes, initial_title = "(?i)^(" .. table.concat(telegram_auxiliary_titles, "|") .. ")$"
}, float = true, center = true, suppress_event = "maximize", ["hyprbars:no_bar"] = no_titlebar })

-- A logout blocker view must not tile over the applications it asks the user
-- to inspect. Match only hics's own window and both available translations.
-- BEGIN logout-blockers-rule
hl.window_rule({ name = "hics-logout-blockers", match = {
    class = "^org\\.hics\\.Shell$",
    initial_title = "^(Applications preventing sign out|Приложения, препятствующие выходу)$"
}, float = true, center = true, no_initial_focus = true })
-- END logout-blockers-rule

-- Pig Stump creates a separate reference window. The editor and its
-- dialogs retain their normal placement and activation policy.
hl.window_rule({ name = "hics-pig-stump-reference", match = {
    class = "^pig-stump$", initial_title = "^Pig Stump — Reference$"
}, float = true, pin = true, keep_aspect_ratio = true, no_initial_focus = true })

-- Authentication and capture tools are screen utilities, never canvas objects.
hl.window_rule({ name = "hyprstack-screen-dialogs", match = {
    class = "(?i)^(gcr-prompter|gcr-system-prompter|org\\.gnome\\.keyring\\.SystemPrompter|polkit-gnome-authentication-agent-1|polkit-kde-authentication-agent-1|swappy|org\\.gnome\\.NautilusPreviewer)$"
}, float = true, center = true, pin = true })
-- Swappy's client header is an editing toolbar without window controls.
-- Explicit product override for the screenshot editor; protocol detection
-- remains exclusively in decoration-policy.cpp.
if no_titlebar then
    hl.window_rule({ name = "hics-screenshot-editor-titlebar", match = {
        class = "^swappy$"
    }, ["hyprbars:no_bar"] = false })
end
-- Stable identities prevent a newly created window reusing a closed address
-- from inheriting its place in the activation history.
local canvas_focus_history = {}
local canvas_close_generation = 0
local canvas_focus_restore_pending = false
local function remember_canvas_focus(window)
    if not eligible(window) then return end
    for i = #canvas_focus_history, 1, -1 do
        if canvas_focus_history[i].address == window.address then table.remove(canvas_focus_history, i) end
    end
    table.insert(canvas_focus_history, 1, { address = window.address, id = window.stable_id })
end
-- Initialise both focus trackers from one snapshot. Sorting once and
-- appending in MRU order avoids scanning and shifting the history for
-- every client during a config reload.
local stack_seen, stack_previous = {}, nil
do
    local active = hl.get_active_window()
    local recent = {}
    for _, window in ipairs(hl.get_windows()) do
        if window.mapped then stack_seen[window.address] = window.stable_id end
        if eligible(window) and window.focus_history_id >= 0 then
            recent[#recent + 1] = {address = window.address, id = window.stable_id, rank = window.focus_history_id}
        end
    end
    table.sort(recent, function(a, b) return a.rank < b.rank end)
    for _, entry in ipairs(recent) do
        canvas_focus_history[#canvas_focus_history + 1] = {address = entry.address, id = entry.id}
    end
    if active and active.mapped then
        stack_previous = {address = active.address, id = active.stable_id}
        remember_canvas_focus(active)
    end
end
-- The viewer shares the chat workspace. Suspend its exclusive mode only
-- while a different application is in front on the same workspace.
function layouts.sync_media_focus(target)
    if not next(layouts.media_sessions) or not target or not target.mapped or target.pinned or not layout_workspace(target.workspace) or layouts.mode() == "canvas" then return end
    hl.timer(function()
        if not target.mapped or target.pinned or hl.get_active_window() ~= target then return end
        for _, session in pairs(layouts.media_sessions) do
            local viewer = session.viewer
            if viewer.mapped and windowIdentity.same(viewer.stable_id, session.id) and viewer.workspace == target.workspace then
                if viewer ~= target and layouts.relations.parent(layouts.relations.get(target)) ~= viewer and viewer.fullscreen == 2 and viewer.fullscreen_client == 2 then
                    session.suspended = true
                    hl.dispatch(hl.dsp.window.fullscreen_state({ window = viewer, internal = 0, client = 2, action = "set" }))
                    if hl.get_active_window() == target then raise(target) end
                elseif viewer == target and session.suspended then
                    session.suspended = false
                    if viewer.fullscreen_client == 2 then
                        hl.dispatch(hl.dsp.window.fullscreen_state({ window = viewer, internal = 2, client = 2, action = "set" }))
                    end
                end
            end
        end
    end, {timeout = 1, type = "oneshot"})
end

hl.on("window.close", function(window)
    local session = layouts.media_sessions[window.address]
    if not session or not windowIdentity.same(session.id, window.stable_id) then return end
    layouts.media_sessions[window.address] = nil
    local parent = session.parent_address and hl.get_window("address:" .. session.parent_address)
    if not parent or not stack_previous or not windowIdentity.same(stack_previous.id, session.id)
        or not eligible(parent) or parent.workspace ~= window.workspace then return end
    local workspace = parent.workspace
    hl.timer(function()
        -- Wait for compositor fallback focus. Do not follow a moved chat,
        -- an unrelated workspace or an address reused after the chat closed.
        if not eligible(parent) or parent.hidden or not windowIdentity.same(parent.stable_id, session.parent_id)
            or parent.workspace ~= workspace or hl.get_active_monitor() ~= parent.monitor
            or parent.monitor.active_workspace ~= workspace then return end
        local active = hl.get_active_window()
        if active and active ~= parent and active.workspace == workspace and not active.pinned
            and not viewer_window(active) and active.fullscreen ~= 2 then
            hl.dispatch(hl.dsp.focus({ window = parent }))
        end
    end, {timeout = 1, type = "oneshot"})
end)
hl.on("window.close", function(window)
    if window and windowIdentity.same(stack_seen[window.address], window.stable_id) then stack_seen[window.address] = nil end
end)
hl.on("window.active", function(window)
    layouts.sync_media_focus(window)
    local previous = stack_previous and hl.get_window("address:" .. stack_previous.address) or nil
    if previous and (not previous.mapped or not windowIdentity.same(previous.stable_id, stack_previous.id)) then previous = nil end
    local known = window and windowIdentity.same(stack_seen[window.address], window.stable_id)
    if window and window.mapped then
        stack_seen[window.address] = window.stable_id
        stack_previous = {address = window.address, id = window.stable_id}
    else
        stack_previous = nil
    end
    -- An accepted activation can target a client in private minimize storage.
    -- Wait until the compositor has finished changing keyboard focus.
    local activated = window and record_for(window)
    if not changing and activated and activated.minimized and not activated.minimized.animating then
        local hidden = activated.minimized
        hl.timer(function()
            if window.mapped and hl.get_active_window() == window and record_for(window) == activated
                and activated.minimized == hidden then layouts.restore_window(window) end
        end, { timeout = 1, type = "oneshot" })
    end
    if not changing and not canvas_focus_restore_pending then remember_canvas_focus(window) end
    if window and window.mapped and (layouts.mode() == "tiling" or layouts.mode() == "stacking") then raise(window) end
    local plugin = hl.plugin.hics_motion
    if not window or not window.mapped or not plugin or not plugin.focus_animation then return end
    local profile = preferences.stackFocusMotion or "expressive"
    local overlap = false
    if previous and previous ~= window and stack_eligible(previous) and stack_eligible(window)
        and previous.workspace.name == window.workspace.name and previous.fullscreen == 0 and window.fullscreen == 0 then
        local a, b = geometry(previous), geometry(window)
        overlap = a.x < b.x + b.width and b.x < a.x + a.width
            and a.y < b.y + b.height and b.y < a.y + a.height
    end
    if changing or canvas_focus_restore_pending or layouts.mode() ~= "stacking" or not known
        or not overlap or overview_active then profile = "off" end
    plugin.focus_animation(window.address, windowIdentity.hex(window.stable_id), profile,
        previous and previous.address or "", previous and windowIdentity.hex(previous.stable_id) or "",
        theme_palette.primary or "d0bcff")
end)

local function replace_binds(keys, action, description, options)
    if type(keys) == "table" then
        for _, value in pairs(keys) do replace_binds(value, action, description, options) end
    elseif type(keys) == "string" and keys:match("%S") then
        hl.unbind(keys)
        hl.bind(keys, action, { description = description, repeating = options == "repeat" })
    end
end
local shortcut_vars = require("variables")
replace_binds(shortcut_vars.kbClipboardPasteLatest, hl.dsp.global("hyprstack:clipboardPasteLatest"), "Clipboard: Paste latest entry")
replace_binds(shortcut_vars.kbToggleWindowFloating, layouts.toggle_floating, "Windows: Toggle floating")
replace_binds(shortcut_vars.kbWindowCycleNext, function() layouts.window_cycle(1) end, "Windows: Next window", "repeat")
replace_binds(shortcut_vars.kbWindowCyclePrev, function() layouts.window_cycle(-1) end, "Windows: Previous window", "repeat")
hl.define_submap("hyprstack-switcher", function()
    local function cycle(direction, description, tab, arrow)
        local keys = {"ALT + " .. tab, arrow}
        if hics_shortcuts and hics_shortcuts.profile == "macos" then keys[3] = "SUPER + " .. tab end
        local function step() layouts.window_cycle(direction) end
        for _, key in ipairs(keys) do
            hl.bind(key, step, {repeating=true, ignore_mods=key == arrow, description=description})
        end
        if hics_shortcuts and hics_shortcuts.repeatInSubmap then
            hics_shortcuts.repeatInSubmap(description, step, keys)
        end
    end
    cycle(1, "Windows: Next window", "Tab", "Right")
    cycle(-1, "Windows: Previous window", "SHIFT + Tab", "Left")
    for key, action in pairs({Up="Up", Down="Down", Home="First", End="Last", Page_Up="PageUp", Page_Down="PageDown"}) do
        hl.bind(key, function()
            if switcher_hold then hl.dispatch(hl.dsp.global("hyprstack:switcher" .. action)) end
        end, { repeating = true, ignore_mods = true, description = "Windows: Switcher " .. action })
    end
    -- Exact modifiers and no key repeat: never consume Ctrl+Alt+Delete
    -- or close another client when the selected card disappears.
    hl.bind("ALT + Delete", function()
        if switcher_hold == "Alt" then hl.dispatch(hl.dsp.global("hyprstack:switcherCloseWindow")) end
    end, { description = "Windows: Close selected window" })
    for _, key in ipairs({"Return", "KP_Enter"}) do
        hl.bind(key, function() layouts.end_switcher("Accept") end,
            { ignore_mods = true, description = "Windows: Activate selected window" })
    end
    hl.bind("Escape", function() layouts.end_switcher("Cancel") end,
        { ignore_mods = true, description = "Windows: Cancel window switching" })
end)
-- Hyprland matches releases against the map active at press time. Cover
-- physical XKB codes as well as keysyms when the cycle key is still held.
do
    local codes = {Alt={64,108}, Super={133,134}, Control={37,105}, Shift={50,62}}
    local function collect(keys)
        if type(keys) == "table" then
            for _, key in pairs(keys) do collect(key) end
        elseif type(keys) == "string" then
            local chord = "+" .. keys:upper():gsub("%s","") .. "+"
            if chord:find("+SUPER+",1,true) then switcher_mods.Super=true end
            if chord:find("+CTRL+",1,true) or chord:find("+CONTROL+",1,true) then switcher_mods.Control=true end
            if chord:match("^%+SHIFT%+[^+]+%+$") then switcher_mods.Shift=true end
        end
    end
    local keys = hics_shortcuts and hics_shortcuts.bindingKeys or function(_, defaults) return defaults end
    collect(keys("Windows: Next window", shortcut_vars.kbWindowCycleNext))
    collect(keys("Windows: Previous window", shortcut_vars.kbWindowCyclePrev))
    for mod, enabled in pairs(switcher_mods) do
        if enabled then
            for _, key in ipairs({mod.."_L", mod.."_R", "code:"..codes[mod][1], "code:"..codes[mod][2]}) do
                hl.bind(key, function()
                    if switcher_hold == mod then layouts.end_switcher("Accept") end
                end, {release=true, non_consuming=true, ignore_mods=true, transparent=true,
                    description="Windows: Activate selected window"})
            end
        end
    end
end
hl.unbind("SUPER + CTRL + F")
hl.bind("SUPER + CTRL + F", layouts.toggle_width, { description = "Windows: Toggle column width" })
hl.bind("SUPER + CTRL + SHIFT + M", function()
    local modes = {"tiling", "scrolling", "stacking", "canvas"}
    for i, mode in ipairs(modes) do if mode == layouts.mode() then layouts.set_mode(modes[i % #modes + 1]); return end end
end, { description = "Windows: Cycle layout modes" })
for workspace = 1, 10 do
    local shortcut = "SUPER + SHIFT + " .. tostring(workspace % 10)
    hl.unbind(shortcut)
    hl.bind(shortcut, function() layouts.move(workspace, false) end,
        { description = "Workspaces: Move window to workspace " .. workspace })
    if per_monitor then
        for _, modifiers in ipairs({ "SUPER", "SUPER + CTRL" }) do
            local focus_shortcut = modifiers .. " + " .. tostring(workspace % 10)
            hl.unbind(focus_shortcut)
            hl.bind(focus_shortcut, function() layouts.focus(workspace) end,
                { description = "Workspaces: Go to workspace " .. workspace })
            local move_shortcut = modifiers .. " + ALT + " .. tostring(workspace % 10)
            hl.unbind(move_shortcut)
            hl.bind(move_shortcut, function() layouts.move(workspace, true) end,
                { description = "Workspaces: Move and follow window to workspace " .. workspace })
        end
    end
end
hl.unbind("SUPER + O")
hl.bind("SUPER + O", hl.dsp.global("hyprstack:overview"), { description = "Shell: Open overview" })
hl.unbind("SUPER + G")
hl.bind("SUPER + G", layouts.toggle_gaps, { description = "Windows: Toggle window gaps" })
hl.unbind("SUPER + SUPER_L")
-- Register with the shortcut editor even on upgrades that keep a user's
-- older keybinds.lua and variables.lua. The editor owns overrides and reset.
hl.bind(require("variables").kbScreenQr or "SUPER + SHIFT + Q",
    hl.dsp.global("hyprstack:screenQr"), { description = "Capture: Copy QR code" })
hl.bind(require("variables").kbScreenSearch or "SUPER + SHIFT + G",
    hl.dsp.global("hyprstack:screenSearch"), { description = "Capture: Circle to Search" })
hl.bind(require("variables").kbScreenOcr or "SUPER + SHIFT + T",
    hl.dsp.global("hyprstack:screenOcr"), { description = "Capture: Copy text from screen" })
hl.unbind("SUPER + D")
-- Wrap the global action so Hyprland can shadow the modifier-only shortcut
-- when another key in a Super chord has already been used.
local superTimer, helpShown
if hics_shortcuts and hics_shortcuts.watchSuper and hl.plugin.hyprbars and hl.plugin.hyprbars.solo_super then
    hics_shortcuts.watchSuper(function()
        helpShown = false
        if superTimer then superTimer:set_enabled(false) end
        superTimer = hl.timer(function()
            superTimer = nil
            if hl.is_key_down("Super_L") and hl.plugin.hyprbars.solo_super() then
                helpShown = true
                hl.dispatch(hl.dsp.global("hyprstack:shortcutHelp"))
            end
        end, {timeout=800, type="oneshot"})
    end)
end
if hics_shortcuts and hics_shortcuts.toggleHints then
    hl.bind("SUPER + F2", hics_shortcuts.toggleHints, {description="Shell: Toggle shortcut hints"})
end
hl.bind("SUPER + SUPER_L", function()
    if superTimer then superTimer:set_enabled(false); superTimer = nil end
    if helpShown then helpShown = false; return end
    if hl.plugin.hyprbars and hl.plugin.hyprbars.solo_super and not hl.plugin.hyprbars.solo_super() then return end
    hl.dispatch(hl.dsp.global("hyprstack:dashboard"))
end, { release = true, ignore_mods = true, transparent = hl.plugin.hyprbars and hl.plugin.hyprbars.solo_super ~= nil,
    description = "Shell: Open dashboard" })
hl.bind("SUPER + D", hl.dsp.global("hyprstack:launcher"), { description = "Shell: Open launcher" })
if per_monitor then
    for _, direction in ipairs({
        { 1, { "SUPER + mouse_down", "CTRL + SUPER + Right", "SUPER + Page_Down", "CTRL + SUPER + mouse_down" },
            { "SUPER + ALT + mouse_down", "SUPER + ALT + Page_Down", "CTRL + SUPER + SHIFT + Right" } },
        { -1, { "SUPER + mouse_up", "CTRL + SUPER + Left", "SUPER + Page_Up", "CTRL + SUPER + mouse_up" },
            { "SUPER + ALT + mouse_up", "SUPER + ALT + Page_Up", "CTRL + SUPER + SHIFT + Left" } },
    }) do
        for _, shortcut in ipairs(direction[2]) do
            hl.unbind(shortcut)
            hl.bind(shortcut, function() layouts.step(direction[1]) end, { repeating = not shortcut:find("mouse_"),
                description = "Workspaces: " .. (direction[1] == 1 and "Next workspace" or "Previous workspace") })
        end
        for _, shortcut in ipairs(direction[3]) do
            hl.unbind(shortcut)
            hl.bind(shortcut, function()
                layouts.move_relative(direction[1])
            end, { repeating = not shortcut:find("mouse_"), description = "Workspaces: Move window to "
                .. (direction[1] == 1 and "next" or "previous") .. " workspace" })
        end
    end
    hl.on("monitor.added", function()
        hl.timer(function()
            layouts.enforce_workspace_banks()
        end, { timeout = 100, type = "oneshot" })
    end)
end
-- Explicit camera controls also work before opening the navigator.
for _, binding in ipairs({{"equal", "zoom in"}, {"minus", "zoom out"}, {"0", "zoom reset"}}) do
    local keys = "SUPER + CTRL + " .. binding[1]
    hl.unbind(keys)
    hl.bind(keys, function()
        if layouts.mode() == "canvas" then layouts.canvas_action(binding[2])
        elseif binding[1] == "0" then layouts.focus(10) end
    end, {repeating = true, description = "Canvas: " .. binding[2]})
end
for _, direction in ipairs({{"Left", "left", -1}, {"Right", "right", 1}, {"Up", "up", 0}, {"Down", "down", 0}}) do
    hl.unbind("SUPER + CTRL + " .. direction[1])
    hl.bind("SUPER + CTRL + " .. direction[1], function()
        if layouts.mode() == "canvas" then return layouts.canvas_action("pan " .. direction[2]) end
        if direction[3] ~= 0 then layouts.step(direction[3]) end
    end, {repeating = true, description = "Canvas: Pan " .. direction[2]})
end
-- Keep callbacks and their descriptions in sync with the current layout.
-- The shortcut help reads hyprctl binds, so it sees the same active actions.
local mode_bindings = {}
local function mode_bind(keys, callback, label, repeating)
    mode_bindings[#mode_bindings + 1] = {keys=keys, callback=callback, label=label, repeating=repeating}
end
refresh_mode_bindings = function()
    for _, bind in ipairs(mode_bindings) do
        hl.unbind(bind.keys)
        hl.bind(bind.keys, bind.callback, {description=bind.label(layouts.mode()), repeating=bind.repeating == true})
    end
end
for _, dir in ipairs({{"Left","H","left","l",-1},{"Right","L","right","r",1},{"Up","K","up","u",-1},{"Down","J","down","d",1}}) do
    local direction, native, step = dir[3], dir[4], dir[5]
    for _, key in ipairs({dir[1], dir[2]}) do
        mode_bind("SUPER + " .. key, function()
            if overview_active and #key == 1 then return hl.dispatch(hl.dsp.global("hyprstack:overview" .. key)) end
            if layouts.mode() == "canvas" then return plugin_action("navigate", direction) end
            if layouts.mode() == "scrolling" and #key == 1 then
                if direction == "left" or direction == "right" then return layouts.focus_column(step) end
                return layouts.step(step)
            end
            hl.dispatch(hl.dsp.focus({direction=native}))
        end, function(mode)
            if mode == "scrolling" and #key == 1 then return "Workspaces: " .. ((direction == "left" or direction == "right") and "Focus column " or "Switch workspace ") .. direction end
            return "Windows: Focus " .. direction
        end, true)
        mode_bind("SUPER + SHIFT + " .. key, function()
            if layouts.mode() == "canvas" then return layouts.canvas_action("nudge " .. direction) end
            if layouts.mode() == "stacking" and #key > 1 then return layouts.move_monitor(direction) end
            if layouts.mode() == "scrolling" and #key == 1 then
                if direction == "up" or direction == "down" then return layouts.move_relative(step) end
                local active = hl.get_active_window()
                local column = active and active.layout and active.layout.column
                if column then
                    for _, other in ipairs(active.workspace:get_windows()) do
                        local candidate = other.layout and other.layout.column
                        if candidate and candidate.index ~= column.index then
                            return hl.dispatch(hl.dsp.layout("swapcol " .. native))
                        end
                    end
                    return
                end
            end
            hl.dispatch(hl.dsp.window.move({direction=direction}))
        end, function(mode)
            if mode == "stacking" and #key > 1 then return "Windows: Move window to monitor " .. direction end
            if mode == "scrolling" and #key == 1 then
                if direction == "left" or direction == "right" then return "Windows: Swap column " .. native end
                return "Workspaces: Move window to " .. (step == 1 and "next" or "previous") .. " workspace"
            end
            return (mode == "canvas" and "Canvas: Move window " or "Windows: Move window ") .. direction
        end, true)
    end
    mode_bind("SUPER + CTRL + " .. dir[1], function()
        if layouts.mode() == "canvas" then return layouts.canvas_action("pan " .. direction) end
        if direction == "left" or direction == "right" then return layouts.step(step) end
        hl.dispatch(hl.dsp.focus({direction=native}))
    end, function(mode)
        if mode == "canvas" then return "Canvas: Pan " .. direction end
        if direction == "left" or direction == "right" then return "Workspaces: " .. (step < 0 and "Previous workspace" or "Next workspace") end
        return "Windows: Focus " .. direction
    end, true)
    mode_bind("SUPER + CTRL + SHIFT + " .. dir[1], function()
        hl.dispatch(hl.dsp.window.resize({x=(direction == "left" or direction == "right") and step * 32 or 0,
            y=(direction == "up" or direction == "down") and step * 32 or 0, relative=true}))
    end, function() return "Windows: Resize window " .. direction end, true)
end
for _, bind in ipairs({{"F","fit","Fit all windows"},{"Return","frame","Centre focused window"},
    {"A","arrange","Arrange canvas windows"},{"Z","undo","Undo canvas action"},
    {"SHIFT + Z","redo","Redo canvas action"},{"BackSpace","back","Return to previous view"}}) do
    local action, label = bind[2], bind[3]
    mode_bind("SUPER + CTRL + " .. bind[1], function()
        if layouts.mode() == "canvas" then layouts.canvas_action(action)
        elseif action == "fit" then layouts.toggle_width() end
    end, function(mode) return mode == "scrolling" and action == "fit" and "Windows: Toggle column width" or "Canvas: " .. label end)
end
for _, zoom in ipairs({{"equal","zoom in","Zoom in"},{"minus","zoom out","Zoom out"},{"0","zoom reset","Reset zoom"},{"SHIFT + equal","zoom in","Zoom in"}}) do
    local key, action, label = zoom[1], zoom[2], zoom[3]
    mode_bind("SUPER + CTRL + " .. key, function()
        if layouts.mode() == "canvas" then layouts.canvas_action(action)
        elseif key == "0" then layouts.focus(10) end
    end, function(mode)
        return mode ~= "canvas" and key == "0" and "Workspaces: Go to workspace 10" or "Canvas: " .. label
    end, true)
end
mode_bind("SUPER + F1", function() hl.dispatch(hl.dsp.global("hyprstack:shortcutHelp")) end,
    function() return "Shell: Keyboard shortcuts" end)
refresh_mode_bindings()

local pip_pattern = "(?i)^(Picture[- ]in[- ]Picture|Картинка в картинке)$"
hl.window_rule({name = "hics-pip", match = {title = pip_pattern}, float = true, pin = true,
    keep_aspect_ratio = true, no_initial_focus = true, ["hyprbars:no_bar"] = no_titlebar})
local picture_in_picture_windows = {}
local pip_path = config_dir .. "/pip-geometry.json"
local pip_saved = read(pip_path)
local pip_timer
local function pip_geometry(window)
    local mon = window.monitor
    if not mon or window.fullscreen ~= 0 or window.hidden or not window.floating then return end
    local box = geometry(window)
    if box.width < 2 or box.height < 2 then return end
    box.x, box.y, box.monitor = box.x - mon.x, box.y - mon.y, mon.name
    box.screenWidth, box.screenHeight = monitor_size(mon)
    return box
end
local function same_pip(a, b)
    return b and a.monitor == b.monitor and a.x == b.x and a.y == b.y
        and a.width == b.width and a.height == b.height
end
local function remember_pip(entry)
    if preferences.pipRemember == false then return end
    local box = pip_geometry(entry.window)
    -- The file supplies a default for new PiPs. Only a change to this
    -- particular window should replace it, even on a final close sample.
    if not box or same_pip(box, entry.last) then return end
    if not same_pip(box, pip_saved) then
        local ok, err = pcall(write, pip_path, box)
        if not ok then print("hics: PiP save failed", err); return end
        pip_saved = box
    end
    entry.last, entry.preferred = box, box
end

-- Some clients move PiP directly without starting a compositor drag.
-- Sample only while PiP exists. A stationary window causes no writes.
local function watch_pip()
    if preferences.pipRemember == false or pip_timer or not next(picture_in_picture_windows) then return end
    pip_timer = hl.timer(function()
        pip_timer = nil
        for address, entry in pairs(picture_in_picture_windows) do
            if entry.window.mapped and entry.window.pinned then remember_pip(entry)
            else picture_in_picture_windows[address] = nil end
        end
        watch_pip()
    end, {timeout = 1000, type = "oneshot"})
end

sync_pip_memory = function()
    if pip_timer then pip_timer:set_enabled(false); pip_timer = nil end
    -- Toggling memory is not itself a move. Keep current clients where the
    -- user left them, and resume sampling only from their current positions.
    for _, entry in pairs(picture_in_picture_windows) do
        entry.last, entry.preferred = pip_geometry(entry.window), nil
    end
    watch_pip()
end

-- Keep the margins to the nearer edges in logical pixels. Old files only
-- contain monitor-relative x/y and continue to use those coordinates.
local function pip_offset(offset, size, old_extent, extent, new_size)
    if type(old_extent) == "number" and old_extent > 0 and old_extent <= 1000000 then
        local far = old_extent - offset - size
        if far < offset then return extent - new_size - far end
    end
    return offset
end
local function restore_pip(entry, box, existing)
    local window = entry.window
    local mon = window.monitor
    if not mon or not box then return end
    for _, field in ipairs({"x","y","width","height"}) do
        if type(box[field]) ~= "number" or math.abs(box[field]) > 1000000 then return end
    end
    local bounds = maximized_geometry(window)
    if box.width <= 1 or box.height <= 1 or bounds.width < 2 or bounds.height < 2 then return end
    local sw, sh = monitor_size(mon)
    local scale = math.min(1, bounds.width / box.width, bounds.height / box.height)
    local width, height = math.max(1, math.floor(box.width * scale)), math.max(1, math.floor(box.height * scale))
    local target = fit_geometry(window, {
        x=mon.x + pip_offset(box.x, box.width, box.screenWidth, sw, width),
        y=mon.y + pip_offset(box.y, box.height, box.screenHeight, sh, height),
        width=width, height=height}, 0)
    -- On config reload, recover the original preference only for a window
    -- already at that position. Never move a different live PiP onto it.
    if not same_pip(geometry(window), target) then
        if existing then return end
        set_geometry(window, target)
    end
    entry.last, entry.preferred = pip_geometry(window), box
end
local function reflow_pips(previous, current)
    for _, entry in pairs(picture_in_picture_windows) do
        local window = entry.window
        local box = window.mapped and window.pinned and pip_geometry(window)
        if box then
            local old, new = previous[box.monitor], current[box.monitor]
            local disconnected = entry.last and not current[entry.last.monitor]
            if new and (disconnected or (old and (old.width ~= new.width or old.height ~= new.height
                or old.x ~= new.x or old.y ~= new.y))) then
                local preferred = entry.preferred or entry.last
                if old and not disconnected and not same_pip(box, entry.last) then
                    -- A drag may have finished between the last sample and resize.
                    box.screenWidth, box.screenHeight = old.width, old.height
                    preferred = box
                end
                restore_pip(entry, preferred)
            end
        end
    end
end
local function place_picture_in_picture(window, existing)
    if not window or not window.mapped then return false end
    local title = (window.title or ""):lower():gsub("-", " ")
    if title ~= "picture in picture" and window.title ~= "Картинка в картинке" then return false end
    if not window.floating then float(window, true) end
    if not window.pinned then hl.dispatch(hl.dsp.window.pin({window = window, action = "enable"})) end
    local entry = picture_in_picture_windows[window.address]
    if not entry or entry.window ~= window then
        entry = {window = window}
        picture_in_picture_windows[window.address] = entry
        if existing or preferences.pipRemember == false then entry.last = pip_geometry(window) end
        if preferences.pipRemember ~= false then restore_pip(entry, pip_saved, existing) end
        watch_pip()
        if not existing then raise(window) end
    end
    return true
end
hl.on("window.close", function(window)
    local entry = picture_in_picture_windows[window.address]
    if entry and entry.window == window then
        picture_in_picture_windows[window.address] = nil
        remember_pip(entry)
    end
end)
for _, window in ipairs(hl.get_windows()) do
    if window.pinned then
        if not place_picture_in_picture(window, true) then layouts.observe_role(window) end
    else
        classify_auxiliary(window)
    end
end
hl.on("window.title", function(window) place_picture_in_picture(window) end)
-- Hyprland already draws pinned windows above regular floating clients.
-- Raising every PiP on focus changes used to cover the selected pinned
-- window and shuffled overlapping videos in Lua hash iteration order.
hl.on("window.open", function(window)
    if place_picture_in_picture(window) then return end
    layouts.observe_role(window)
    classify_auxiliary(window)
    local parent = layouts.relations.parent(layouts.relations.get(window))
    if parent and eligible(parent) and eligible(window) and not parent.hidden and parent.workspace ~= window.workspace then
        move_to_workspace(window, key(parent.workspace))
    end
    if layouts.mode() == "canvas" then return end
    place_telegram_webview(window)
    schedule_float_center(window)
    place_viewer(window)
    sync_window(window)
    if window.fullscreen == 2 then layouts.fullscreen_space(window) end
    schedule_viewer(window)
end)
hl.on("window.title", function(window)
    local class = (window.class or ""):lower()
    if class == "steam" or class == "portproton" then classify_auxiliary(window) end
    schedule_viewer(window)
end)
hl.on("window.move_to_workspace", sync_window)
local function sync_stacking_fullscreen(window)
    if viewer_window(window) then
        schedule_viewer(window)
        return
    end
    if changing or layouts.mode() ~= "stacking" or not stack_eligible(window) then return end
    local internal, client = window.fullscreen, window.fullscreen_client
    local record = record_for(window)
    if internal == 2 and record then
        if not record.minimized then
            cancel_minimize(window)
            visual_animation(window, "clear")
        end
        record.video_fullscreen = true
        return
    end
    if internal == 0 and (client == 0 or client == 1) and record and record.video_fullscreen then
        record.video_fullscreen = nil
        if record.maximized then
            set_maximized(window, true)
            save()
            return
        elseif record.snapped then
            local box = snapped_geometry(window, record.snapped.zone)
            if box then set_geometry(window, box) end
        end
    end
    if internal == 1 or (internal == 0 and client == 0 and record and record.maximized) then
        local maximized = record and record.maximized
        hl.timer(function()
            if layouts.mode() ~= "stacking" or not stack_eligible(window) or record_for(window) ~= record
                or (record and (record.minimized or record.maximized ~= maximized))
                or window.fullscreen ~= internal or window.fullscreen_client ~= client then return end
            set_maximized(window, internal == 1)
            save()
        end, { timeout = 1, type = "oneshot" })
    end
end
-- fullscreen_state updates its internal and client flags sequentially. Public
-- fullscreen callbacks can observe the old client flag during that dispatch.
-- Read the settled pair once, outside the controller's state transaction.
-- Keep the home workspace across reloads. Hyprland retains the pre-fullscreen
-- floating rectangle when moving a fullscreen window with follow enabled.
function layouts.fullscreen_space(window)
    if changing or not eligible(window) or viewer_window(window) then return end
    local record = record_for(window)
    if not record and window.fullscreen == 2 and layouts.mode() ~= "canvas" then
        record = { id = window.stable_id }
        records[window.address] = record
    end
    if not record or record.minimized then return end
    local space = record.fullscreen_space
    if window.fullscreen == 2 then
        if space or layouts.mode() == "canvas" then return end
        if window.workspace.name:match("^hics%-fullscreen%-") then return end
        local target = "name:hics-fullscreen-" .. tostring(window.workspace.id) .. "-" .. windowIdentity.hex(window.stable_id)
        if key(window.workspace) == target then return end
        record.fullscreen_space = { home = key(window.workspace), target = target }
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = true }))
        if key(window.workspace) ~= target then record.fullscreen_space = nil end
        save()
    elseif space then
        record.fullscreen_space = nil
        if key(window.workspace) == space.target then
            hl.dispatch(hl.dsp.window.move({ window = window, workspace = space.home,
                follow = hl.get_active_window() == window }))
        end
        save()
    end
end
local fullscreen_state_timers = {}
hl.on("window.fullscreen", function(window)
    -- Preserve even a fullscreen round trip completed within one IPC request.
    if not changing and layouts.mode() == "stacking" and stack_eligible(window) and window.fullscreen == 2 then
        local record = record_for(window)
        if record then record.video_fullscreen = true end
    end
    local address = window.address
    if fullscreen_state_timers[address] then fullscreen_state_timers[address]:set_enabled(false) end
    fullscreen_state_timers[address] = hl.timer(function()
        fullscreen_state_timers[address] = nil
        if window.mapped then
            layouts.fullscreen_space(window)
            sync_stacking_fullscreen(window)
        end
    end, {timeout = 1, type = "oneshot"})
end)
hl.on("window.close", function(window)
    local record = record_for(window)
    local space = record and record.fullscreen_space
    local monitor = window.monitor
    if space and monitor and monitor.active_workspace and key(monitor.active_workspace) == space.target then
        hl.dispatch(hl.dsp.focus({ workspace = space.home }))
    end
    local timer = fullscreen_state_timers[window.address]
    if timer then timer:set_enabled(false); fullscreen_state_timers[window.address] = nil end
end)
-- Layout changes and late layer-shell reservations share the same calculation.
-- Keep the saved normal rectangle intact. Do not call snap() here: it would
-- change focus, restack clients and reopen the picker on every panel resize.
function layouts.refresh_maximized_windows()
    if changing or layouts.mode() ~= "stacking" then return end
    for _, window in ipairs(hl.get_windows()) do
        local record = record_for(window)
        if record and (record.maximized or record.snapped) and not record.minimized and window.monitor
            and window.fullscreen == 0 and stack_eligible(window) then
            local bounds = record.maximized and maximized_geometry(window) or snapped_geometry(window, record.snapped.zone)
            local previous = geometry(window)
            if bounds and bounds.width > 0 and bounds.height > 0
                and (math.abs(previous.x - bounds.x) > .5 or math.abs(previous.y - bounds.y) > .5
                    or math.abs(previous.width - bounds.width) > .5 or math.abs(previous.height - bounds.height) > .5) then
                set_geometry(window, bounds)
            end
        end
    end
end
local function monitor_rectangles()
    local rectangles = {}
    for _, monitor in ipairs(hl.get_monitors()) do
        local width, height = monitor_size(monitor)
        rectangles[monitor.name] = { x = monitor.x, y = monitor.y, width = width, height = height }
    end
    return rectangles
end
local monitor_rects = monitor_rectangles()
-- Hyprland moves live clients with their output, but it cannot translate
-- normal rectangles kept by the shell for a later restore. Do not clamp
-- them here: the usable area can still change before the user restores.
local function translate_restore_boxes(window, previous)
    local record = record_for(window)
    if not record then return false end
    local hidden = record.minimized
    local name = hidden and hidden.monitor or (window.monitor and window.monitor.name)
    local origin = record.origin
    if not hidden and origin and previous[origin.monitor] and not monitor_rects[origin.monitor] then
        name = origin.monitor
    end
    local old, current = previous[name], monitor_rects[name]
    local migrated = false
    if not current and (hidden or old) then
        -- Hyprland migrates the private storage workspace on unplug. The
        -- dock and overview look up the return monitor stored here instead.
        local workspace = hidden and hl.get_workspace(hidden.workspace)
        local target = workspace and workspace.monitor
        if not target or not monitor_rects[target.name] then target = window.monitor end
        if not target or not monitor_rects[target.name] then target = hl.get_active_monitor() end
        current = target and monitor_rects[target.name]
        if not current then return false end
        if hidden then hidden.monitor = target.name end
        if origin and origin.monitor == name then origin.monitor = target.name end
        local cached = record.stacking_state
        if cached and cached.monitor == name then
            cached.monitor = target.name
            if not old and cached.monitor_x and cached.monitor_y then
                old = {x=cached.monitor_x, y=cached.monitor_y}
            end
        end
        migrated = true
    end
    if not old or not current or (old.x == current.x and old.y == current.y) then return migrated end
    local function translate(box)
        -- stacking_state can reference this table and has its own origin.
        return {x=box.x + current.x - old.x, y=box.y + current.y - old.y,
            width=box.width, height=box.height}
    end
    local placement = record.maximized or record.snapped
    if placement and placement.geometry then placement.geometry = translate(placement.geometry) end
    if hidden and hidden.geometry then hidden.geometry = translate(hidden.geometry) end
    if record.floating_geometry then record.floating_geometry = translate(record.floating_geometry) end
    return migrated or placement or hidden or record.floating_geometry
end
local function keep_visible_floats(previous)
    if layouts.mode() ~= "stacking" then return end
    for _, window in ipairs(hl.get_windows()) do
        local monitor = window.monitor
        local old = monitor and previous[monitor.name]
        local current = monitor and monitor_rects[monitor.name]
        local record = record_for(window)
        if old and current and stack_eligible(window) and window.floating and not window.hidden
            and window.fullscreen == 0 and not (record and (record.maximized or record.minimized or record.snapped))
            and (old.x ~= current.x or old.y ~= current.y or old.width ~= current.width or old.height ~= current.height) then
            local box = geometry(window)
            local header = header_height(window)
            local function contained(x, y)
                return box.x >= x - 1 and box.y - header >= y - 1
                    and box.x + box.width <= x + old.width + 1
                    and box.y + box.height <= y + old.height + 1
            end
            -- Hyprland may already translate floats when moving an output.
            -- Preserve deliberately offscreen windows; only recover rectangles
            -- that fit the old viewport (before or after that translation).
            if contained(old.x, old.y) or contained(current.x, current.y) then
                local bounds = maximized_geometry(window)
                if bounds.width > 0 and bounds.height > 0 then
                    local width, height = math.min(box.width, bounds.width), math.min(box.height, bounds.height)
                    local x = math.max(bounds.x, math.min(box.x, bounds.x + bounds.width - width))
                    local y = math.max(bounds.y, math.min(box.y, bounds.y + bounds.height - height))
                    if math.abs(x - box.x) > .5 or math.abs(y - box.y) > .5
                        or math.abs(width - box.width) > .5 or math.abs(height - box.height) > .5 then
                        set_geometry(window, {x=x, y=y, width=width, height=height})
                    end
                end
            end
        end
    end
end
hl.on("monitor.layout_changed", function()
    local previous = monitor_rects
    monitor_rects = monitor_rectangles()
    layouts.monitor_directions()
    reflow_pips(previous, monitor_rects)
    if changing then return end
    layouts.refresh_maximized_windows()
    keep_visible_floats(previous)
    local moved = false
    for _, window in ipairs(hl.get_windows()) do
        if translate_restore_boxes(window, previous) then moved = true end
        sync_window(window)
    end
    if moved then save() end
end)
hl.on("window.close", function(window)
    local recent = canvas_focus_history[1]
    local restore = layouts.mode() == "canvas" and recent and recent.address == window.address
        and windowIdentity.same(recent.id, window.stable_id)
    for i = #canvas_focus_history, 1, -1 do
        local entry = canvas_focus_history[i]
        if entry.address == window.address and windowIdentity.same(entry.id, window.stable_id) then
            table.remove(canvas_focus_history, i)
        end
    end
    if restore then
        canvas_focus_restore_pending = true
        canvas_close_generation = canvas_close_generation + 1
        local generation = canvas_close_generation
        local candidates = {}
        for _, entry in ipairs(canvas_focus_history) do table.insert(candidates, entry) end
        -- Hyprland completes unmapping and its fallback focus after this event.
        -- Select from the history captured before that fallback changes it.
        hl.timer(function()
            if generation ~= canvas_close_generation then return end
            canvas_focus_restore_pending = false
            if layouts.mode() ~= "canvas" then return end
            for _, entry in ipairs(candidates) do
                local candidate = hl.get_window("address:" .. entry.address)
                local record = candidate and record_for(candidate)
                if eligible(candidate) and windowIdentity.same(candidate.stable_id, entry.id) and not candidate.hidden
                    and not (record and record.minimized) then
                    hl.dispatch(hl.dsp.focus({ window = candidate }))
                    remember_canvas_focus(candidate)
                    return
                end
            end
        end, { timeout = 1, type = "oneshot" })
    end
    local saved = canvas_snapshot.windows and canvas_snapshot.windows[window.address]
    if saved and windowIdentity.same(saved.id, window.stable_id) then
        canvas_snapshot.windows[window.address] = nil
    end
    local record = records[window.address]
    if record and not windowIdentity.same(record.id, window.stable_id) then return end
    cancel_minimize(window)
    records[window.address] = nil
    save()
end)
hl.on("config.reloaded", function()
    refresh_decorations(false)
    layouts.effects()
    layouts.tiling()
    for _, window in ipairs(hl.get_windows()) do schedule_viewer(window) end
end)

-- Runtime records survive config reloads, but never another compositor session.
do
    local live = {}
    for _, window in ipairs(hl.get_windows()) do live[window.address] = window.stable_id end
    for _, entries in ipairs({records, canvas_snapshot.windows}) do
        for address, record in pairs(entries) do
            if not windowIdentity.same(live[address], record.id) then entries[address] = nil end
        end
    end
end
-- Reloading during an animation completes the bookkeeping without losing an
-- application in a tiny rectangle on the visible desktop.
for _, window in ipairs(hl.get_windows()) do
    local record = record_for(window)
    if record and record.minimized and record.minimized.animating then
        finish_minimize(window, record.minimized)
    end
end
local initial_views, prepare_banks = prepare_workspace_banks()
local initial_active, initial_focused = hl.get_active_window(), hl.get_active_monitor()
if per_monitor then
    -- Monitor managers can append conflicting workspace rules after this file.
    -- Reapply the banks after all configuration sources and their persistent
    -- workspaces have loaded, then restore the views captured before parsing.
    local reload_focus_pending = false
    local function remember_navigation()
        -- A click or an external dispatcher can change focus before the delayed
        -- bank repair. Preserve it just like navigation through our bindings.
        if reload_focus_pending and not changing then navigation_since_reload = true end
    end
    hl.on("window.active", remember_navigation)
    hl.on("workspace.active", remember_navigation)
    hl.on("monitor.focused", remember_navigation)
    hl.on("config.reloaded", function()
        apply_workspace_bank_rules()
        reload_focus_pending = true
        hl.timer(function()
            reload_focus_pending = false
            layouts.enforce_workspace_banks()
            if not navigation_since_reload then restore_focus(initial_active, initial_focused, initial_views) end
        end, { timeout = 100, type = "oneshot" })
    end)
end
change(function()
    prepare_banks()
    for _, workspace in ipairs(hl.get_workspaces()) do
        if layout_workspace(workspace) and layouts.mode() == "stacking" then
            stack(workspace)
        elseif layouts.mode() ~= "canvas" then
            for _, window in ipairs(workspace:get_windows()) do
                local record = record_for(window)
                if record and record.stacked then tile(workspace); break end
            end
        end
    end
end, initial_views)
refresh_decorations(false)
local normalized_columns, recovered_placements = false, false
-- Existing maximized floats may still carry the old unsynchronized property
-- after a reload. Repair it without changing their size, focus or workspace.
for _, window in ipairs(hl.get_windows()) do
    if translate_restore_boxes(window, monitor_rects) then recovered_placements = true end
    place_telegram_webview(window)
    -- A config reload also destroys Lua timers. A restored window has no
    -- minimized record, so its native transformer must be cleared explicitly.
    visual_animation(window, "clear")
    if eligible(window) then
        if layouts.mode() == "stacking" and window.floating and window.fullscreen == 0 then
            hl.dispatch(hl.dsp.window.move({ window = window, x = 0, y = 0, relative = true }))
        end
        if layouts.mode() == "scrolling" and visual_animation(window, "normalize-tiled-maximize") then
            local record = record_for(window)
            if record then record.scroll = scroll_position(window) end
            normalized_columns = true
        end
        hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "sync_fullscreen", value = "1" }))
        local record = record_for(window)
        hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "rounding",
            value = layouts.mode() == "stacking" and record and (record.maximized or record.snapped) and "0" or "unset" }))
    end
end
if normalized_columns or recovered_placements or next(desktop_orders) then save() end
layouts.effects()
layouts.tiling()
layouts.shadows()


-- A canvas is opt-in; a normal session keeps its existing layout and windows.
-- The plugin arrives through the session start, so retry for a while instead
-- of assuming it is present at config time.
if requested_mode == "canvas" then
    local attempts = 0
    local function try_canvas()
        if hl.plugin.spatialoverview then
            local ok, err = pcall(function() layouts.set_mode("canvas", true) end)
            if not ok then preferences.mode = preferences.canvasReturnMode or "scrolling"; save(); print("Hyprstack canvas: " .. tostring(err)) end
        elseif attempts < 80 then
            attempts = attempts + 1
            hl.timer(try_canvas, {timeout = 250, type = "oneshot"})
        else
            preferences.mode = preferences.canvasReturnMode or "scrolling"; save()
            print("Hyprstack canvas: canvas plugin did not load; staying in " .. preferences.mode)
        end
    end
    hl.timer(try_canvas, {timeout = 150, type = "oneshot"})
elseif hl.plugin.hyprbars and hl.plugin.hyprbars.overview_hooks then
    hl.plugin.hyprbars.overview_hooks(true)
end

-- Run after mode-dependent bindings have replaced their defaults.
do
    local profile=hics_shortcuts and hics_shortcuts.profile
    local function shortcut(key,label,callback)
        hl.bind(key,callback,{profileAction=true,description=label})
    end
    -- Serialize the window list once per shortcut, even when dispatching a
    -- move or focus synchronously calls another handler that requests a save.
    local function batch(callback)
        if batch_dirty ~= nil then return callback() end
        batch_dirty = false
        local ok, err = pcall(callback)
        local dirty = batch_dirty
        batch_dirty = nil
        if dirty then save() end
        if not ok then error(err) end
    end
    local function group(action)
        local active = hl.get_active_window()
        if not active or protected_shell_window(active) then return end
        local class = active.class
        local matches = {}
        for _, w in ipairs(hl.get_windows()) do
            -- Avoid reading /proc for unrelated clients. Freeze identities
            -- before closing the first window can also dismiss its dialogs.
            if w.mapped and (w == active or (class and class ~= "" and w.class == class and not protected_shell_window(w))) then
                table.insert(matches, {address = w.address, id = w.stable_id})
            end
        end
        if action == "next" or action == "previous" then
            if #matches < 2 then return end
            table.sort(matches, function(a, b) return windowIdentity.less(a.id, b.id) end)
            local step = action == "next" and 1 or -1
            for i, w in ipairs(matches) do
                if w.address == active.address then
                    local target = matches[(i - 1 + step) % #matches + 1]
                    layouts.action("dock-activate", target.address, target.id)
                    return
                end
            end
        else
            batch(function()
                for _, w in ipairs(matches) do layouts.action(action, w.address, w.id) end
            end)
        end
    end
    if profile=="windows" then
        shortcut("SUPER + I","Shell: Open settings",hl.dsp.global("hyprstack:nexus"))
        shortcut("SUPER + R","Shell: Open launcher",hl.dsp.global("hyprstack:launcher"))
        shortcut("SUPER + M","Windows: Minimize window",function() layouts.action("minimize") end)
        local function show_desktop()
            local monitor = hl.get_active_monitor()
            if not monitor or not monitor.active_workspace or layouts.mode() ~= "stacking" then return end
            local ws = monitor.active_special_workspace or monitor.active_workspace
            if not layout_workspace(ws) then return end
            local id, active = key(ws), hl.get_active_window()
            local restore, visible = {}, {}
            local previous
            for _, w in ipairs(hl.get_windows()) do
                local record = w.mapped and record_for(w)
                local hidden = record and record.minimized
                if hidden then
                    local group = hidden.showDesktop
                    if group and hidden.monitor == monitor.name and hidden.workspace == id then
                        if group.focused and not previous then previous = w else table.insert(restore, w) end
                    end
                elseif w.mapped and w.workspace == ws and not w.pinned and not w.hidden then
                    table.insert(visible, w)
                end
            end
            if previous or #restore > 0 then
                -- A window opened or selected in the meantime keeps focus.
                local last = previous or table.remove(restore)
                for _, w in ipairs(restore) do layouts.restore_window(w, false) end
                layouts.restore_window(last, not active)
                if active and active.mapped and active.workspace == ws then raise(active) end
                return
            end
            for _, w in ipairs(visible) do
                if not protected_shell_window(w) then
                    local hidden = layouts.action("minimize", w.address, w.stable_id)
                    -- The marker expires with this exact minimize operation,
                    -- including individual restores, closing and address reuse.
                    if hidden then hidden.showDesktop = {focused = w == active} end
                end
            end
        end
        shortcut("SUPER + D","Windows: Show desktop",function() batch(show_desktop) end)
    elseif profile=="macos" then
        shortcut("SUPER + Q","Windows: Close application windows",function() group("close") end)
        shortcut("SUPER + H","Windows: Hide application",function() group("minimize") end)
        shortcut("SUPER + M","Windows: Minimize window",function() layouts.action("minimize") end)
        shortcut("SUPER + grave","Windows: Next application window",function() group("next") end)
        shortcut("SUPER + SHIFT + grave","Windows: Previous application window",function() group("previous") end)
        shortcut("SUPER + Tab","Windows: Next window",function() layouts.window_cycle(1) end)
        shortcut("SUPER + SHIFT + Tab","Windows: Previous window",function() layouts.window_cycle(-1) end)
    end
end
hl.bind("SUPER + ALT + mouse:272", function()
    local bars=hl.plugin.hyprbars
    if bars and bars.chalk then bars.chalk() end
end, {description="Presentation: Draw on screen"})
hl.bind("SUPER + ALT + Z", hl.dsp.event("hics-chalk:undo"), {description="Presentation: Undo stroke"})
hl.bind("SUPER + ALT + BackSpace", hl.dsp.event("hics-chalk:clear"), {description="Presentation: Clear drawing"})
if hics_shortcuts and hics_shortcuts.finish then hics_shortcuts.finish() end
return layouts
