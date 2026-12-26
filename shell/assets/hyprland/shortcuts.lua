-- Keep the original Lua callbacks; never serialize or replay __lua identifiers.
local config_root=(os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME").."/.config")
package.path=package.path..";"..config_root.."/hypr/?.lua"
local json = require("utils.json")
local M = {}
function M.install()
    local config_dir=(os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME").."/.config").."/hics"
    local settings={}
    local f=io.open(config_dir.."/workspace.json","r")
    if f then local ok,data=pcall(json.decode,f:read("*a"));f:close();if ok then settings=data.shortcuts or {} end end
    local bind,submap=hl.bind,hl.define_submap
    -- Avoid editor overrides for the escape hatch itself. The compositor
    -- releases the map even if the settings process disappears mid-recording.
    local recordTimer
    function M.recording(active)
        local currentMap=hl.get_current_submap()
        if not active then
            if recordTimer then recordTimer:set_enabled(false); recordTimer=nil end
            if currentMap=="hics-record" then hl.dispatch(hl.dsp.submap("reset")) end
            return
        end
        if currentMap and currentMap~="" and currentMap~="reset" then return end
        hl.dispatch(hl.dsp.submap("hics-record"))
        if recordTimer then recordTimer:set_enabled(false) end
        recordTimer=hl.timer(function() recordTimer=nil; M.recording(false) end,{timeout=15000,type="oneshot"})
    end
    submap("hics-record",function()
        bind("Escape",function() M.recording(false) end,{description="Cancel shortcut recording",non_consuming=true})
    end)
    local current=""
    M.profile=settings.profile or "hics"
    -- Layer the profile below user overrides. Disabled actions stay disabled,
    -- and new defaults cannot claim a chord reserved by the user.
    local occupied={}
    local function canonical(chord)
        local parts={}
        for part in chord:upper():gmatch("[^+%s]+") do table.insert(parts,part=="CONTROL" and "CTRL" or part) end
        table.sort(parts)
        return table.concat(parts,"+")
    end
    local function reserve(action,map)
        if not action.disabled then
            for _,key in ipairs(action.keys or {}) do occupied[map.."\n"..canonical(key)]=true end
        end
    end
    for id,a in pairs(settings.overrides or {}) do reserve(a,id:match("\n(.*)$") or "") end
    for _,a in ipairs(settings.custom or {}) do reserve(a,a.submap or "") end
    local mappings={
        windows={
            ["SUPER+D"]="SUPER + Space", ["SUPER+Q"]="ALT + F4", ["SUPER+O"]="SUPER + Tab",
            ["CTRL+SUPER+L"]="SUPER + L", ["SUPER+L"]=false, ["SUPER+M"]="SUPER + ALT + M",
            ["SUPER+R"]="SUPER + F4", ["SUPER+N"]="SUPER + A",
        },
        macos={
            ["SUPER+D"]="SUPER + Space", ["SUPER+Q"]="SUPER + W", ["SUPER+W"]="SUPER + B",
            ["SUPER+M"]="SUPER + ALT + M", ["SUPER+H"]=false,
            ["SUPER+SHIFT+S"]="SUPER + SHIFT + 4", ["SUPER+SHIFT+4"]="SUPER + SHIFT + S",
            ["PRINT"]="SUPER + SHIFT + 3", ["SUPER+SHIFT+3"]="Print",
            ["SUPER+RETURN"]="SUPER + T", ["SUPER+O"]="SUPER + F3",
        }
    }
    local map={}
    for key,value in pairs(mappings[M.profile] or {}) do map[canonical(key)]=value end
    local function remap(key)
        local name=canonical(key)
        if map[name]~=nil then return map[name] end
        return key
    end
    local unbind=hl.unbind
    if mappings[M.profile] then
        hl.unbind=function(key,...)
            local mapped=key
            if current=="" and type(key)=="string" then mapped=remap(key) end
            -- A later layout refresh must not erase an earlier personal binding.
            if not mapped or (type(mapped)=="string" and occupied[current.."\n"..canonical(mapped)]) then return end
            return unbind(mapped,...)
        end
    end
    local catalogue={}
    local cast = false
    function M.syncHints()
        hl.dispatch(hl.dsp.event("hics-hint-sync:" .. (cast and "on" or "off")))
    end
    function M.toggleHints()
        cast = not cast
        hl.dispatch(hl.dsp.event("hics-hint:" .. (cast and "on" or "off")))
    end
    -- Only registered modifier shortcuts can be displayed. There is no stream of
    -- typed keys, application text, custom command arguments or password input.
    -- Keep native dispatchers in Lua. Only descriptions and effective chords
    -- leave this process, never command lines or callback identifiers.
    local recovery, serial = {}, 0
    local ready = false
    local generation = tostring(os.time()) .. tostring(math.random(10000000,99999999))
    local function remember(keys,callback,options)
        local handle=bind(keys,callback,options)
        if current=="" and not options.mouse and not options.release and
            type(options.description)=="string" and options.description:match("^Shell: ") then
            serial=serial+1
            recovery[canonical(keys)]={index=serial,keys=keys,callback=callback,options=options,handle=handle}
        end
        return handle
    end
    function M.recover(token,index)
        if token~=generation or not ready then return false end
        for _,entry in pairs(recovery) do
            if entry.index==index and entry.ready then
                local valid,enabled=pcall(function() return entry.handle:is_enabled() end)
                if valid and enabled then return false end
                entry.handle=bind(entry.keys,entry.callback,entry.options)
                return true
            end
        end
        return false
    end
    local function register(keys, callback, options)
        local first = keys:upper():match("^%s*([A-Z]+)%s*%+")
        local modified = first == "SUPER" or first == "CTRL" or first == "ALT" or first == "CONTROL"
        if options.locked or options.mouse or options.release
            or options.repeating or not modified or keys:find("SUPER_L")
            or options.description == "Shell: Toggle shortcut hints" then
            return remember(keys,callback,options)
        end
        -- Native dispatcher objects must retain their press/release lifecycle.
        bind(keys, function()
            if cast then hl.dispatch(hl.dsp.event("hics-hint:" .. keys)) end
        end, {non_consuming=true,transparent=true})
        return remember(keys,callback,options)
    end
    function M.bindingKeys(description, defaults)
        local action = (settings.overrides or {})[description.."\n"]
        if not action then return defaults end
        return not action.disabled and action.keys or {}
    end
    -- The user's global cycling keys should continue to work after entering
    -- the switcher. A deliberate submap override or reserved chord wins.
    function M.repeatInSubmap(description, callback, defaults)
        local overrides = settings.overrides or {}
        local action = overrides[description.."\n"]
        if not action or action.disabled or overrides[description.."\n"..current] then return end
        local used = {}
        for _, key in ipairs(defaults) do used[canonical(key)] = true end
        -- Navigation and dismissal already ignore modifiers in this map.
        local navigation = {LEFT=true, RIGHT=true, UP=true, DOWN=true, HOME=true, END=true,
            PAGE_UP=true, PAGE_DOWN=true, RETURN=true, KP_ENTER=true, ESCAPE=true}
        for _, key in ipairs(action.keys or {}) do
            local name = canonical(key)
            local last = key:upper():match("([^+%s]+)%s*$")
            if not navigation[last] and not used[name] and not occupied[current.."\n"..name] then
                used[name] = true
                bind(key, callback, {description=description, repeating=(action.flags or {}).repeating ~= false})
            end
        end
    end
    function M.watchSuper(callback)
        bind("SUPER + SUPER_L",callback,{non_consuming=true,transparent=true})
    end
    local flags={"locked","mouse","release","repeating","long_press","non_consuming","transparent"}
    hl.bind=function(keys,callback,options)
        options=options or {}
        local description=options.description
        if type(description)=="function" then local ok,value=pcall(description);description=ok and value or nil end
        if type(description)~="string" or description=="" then description="Custom: "..keys end
        local labelled={};for k,v in pairs(options) do labelled[k]=v end
        labelled.description=description;options=labelled
        local id=description.."\n"..current
        -- Legacy keybinds.lua registers the launcher on solo Super before
        -- layouts.lua assigns it to the dashboard. Keep it out of the editor.
        if id=="Shell: Open launcher\n" and keys:upper():gsub("%s","")=="SUPER+SUPER_L" then
            return remember(keys,callback,options)
        end
        if current=="" and not options.profileAction then keys=remap(keys) end
        options.profileAction=nil
        if not keys then return end
        local entry=catalogue[id] or {id=id,description=description,submap=current,keys={},flags={}}
        if not catalogue[id] then catalogue[id]=entry end
        if not (function() for _,k in ipairs(entry.keys) do if k==keys then return true end end return false end)() then table.insert(entry.keys,keys) end
        for _,flag in ipairs(flags) do if options[flag]~=nil then entry.flags[flag]=options[flag] end end
        local override=(settings.overrides or {})[id]
        if not override then
            if occupied[current.."\n"..canonical(keys)] and mappings[M.profile] then return end
            return register(keys,callback,options)
        end
        if override.disabled then return end
        local applied={};for k,v in pairs(options) do applied[k]=v end
        for _,flag in ipairs(flags) do if (override.flags or {})[flag]~=nil then applied[flag]=override.flags[flag] end end
        local result
        for _,key in ipairs(override.keys or {}) do
            unbind(key)
            result=register(key,callback,applied)
        end
        return result
    end
    hl.define_submap=function(name,callback,...)
        return submap(name,function(...)
            local previous=current;current=name
            local result=table.pack(pcall(callback,...));current=previous
            if not result[1] then error(result[2]) end
            return table.unpack(result,2,result.n)
        end,...)
    end
    -- finish() runs both at the end of layouts.lua and on config.reloaded.
    -- Register supporting bindings only once per Lua context.
    local function installFallback()
        -- Common application shortcuts are usually not compositor bindings.
        -- Only mirror these fixed chords. Do not observe raw keyboard input.
        for _,key in ipairs({"C","V","X","Z","Y","A","S","F","P","T","W","N","O","L","Tab"}) do
            local chord = "CTRL + " .. key
            bind(chord, function()
                if cast then hl.dispatch(hl.dsp.event("hics-hint:" .. chord)) end
            end, {non_consuming=true,transparent=true})
        end
        local base=os.getenv("HICS_DATA_DIR") or os.getenv("HYPRSTACK_DATA_DIR") or "/usr/share/hics"
        local ok,install=pcall(dofile,base.."/shell/assets/hyprland/plain-bindings.lua")
        if ok and type(install)=="function" then
            local rescue="hics-plain"
            local automatic=false
            local chord="SUPER + CTRL + ALT + P"
            function M.plain(action)
                local currentMap=hl.get_current_submap() or ""
                if action=="ready" and not automatic then return end
                if currentMap==rescue then
                    if action=="crash" or action=="on" then return end
                    hl.dispatch(hl.dsp.submap("reset"))
                    automatic=false
                elseif action=="ready" or action=="off" then
                    automatic=false
                    return
                elseif currentMap=="" or currentMap=="reset" or currentMap=="default"
                    or (action=="crash" and currentMap=="hyprstack-switcher") then
                    automatic=action=="crash"
                    hl.dispatch(hl.dsp.submap(rescue))
                    hl.dispatch(hl.dsp.exec_cmd("hyprctl notify 0 7000 0 'Hyprland | Super+Enter: kitty | Super+Space: fuzzel | Ctrl+Alt+Super+P: hics'"))
                end
            end
            local function toggle() M.plain("toggle") end
            submap(rescue,function()
                install(bind,false)
                bind(chord,toggle,{description="Plain: Return to hics shortcuts"})
            end)
            bind(chord,toggle,{description="Session: Toggle plain Hyprland shortcuts"})
        end
    end
    local installed=false
    M.finish=function()
        for _,action in ipairs(settings.custom or {}) do
            if not action.disabled and action.command and action.command~="" then
                local options={description=action.description}
                for _,flag in ipairs(flags) do options[flag]=(action.flags or {})[flag] end
                local install=function() for _,key in ipairs(action.keys or {}) do unbind(key);register(key,hl.dsp.exec_cmd(action.command),options) end end
                if action.submap and action.submap~="" then submap(action.submap,install) else install() end
            end
        end
        if not installed then
            installed=true
            installFallback()
        end
        local expected={}
        for _,entry in pairs(recovery) do
            local ok,enabled=pcall(function() return entry.handle:is_enabled() end)
            if ok and enabled then
                entry.ready=true
                table.insert(expected,{index=entry.index,keys=entry.keys,description=entry.options.description})
            end
        end
        ready=true
        local actions={};for _,entry in pairs(catalogue) do table.insert(actions,entry) end
        local runtime=os.getenv("XDG_RUNTIME_DIR");local signature=os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
        if runtime and signature and signature:match("^[%w_.-]+$") then
            local path=runtime.."/hics-shortcuts-"..signature..".json"
            local out=io.open(path..".tmp","w")
            if out then out:write(json.encode({actions=actions,recovery=expected,generation=generation}));out:close();os.rename(path..".tmp",path) end
        end
    end
    hl.on("config.reloaded",function() M.finish() end)
    return M
end
return M
