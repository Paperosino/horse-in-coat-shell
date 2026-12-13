-- Shared by the independent login session and the in-session rescue submap.
-- Only compositor dispatchers and programs installed by hic-shell are used.
return function(bind, standalone)
    local function key(chord, action, label, flags)
        flags = flags or {}
        flags.description = "Plain: " .. label
        bind(chord, action, flags)
    end
    local function app(chord, command, label)
        key(chord, hl.dsp.exec_cmd(command), label)
    end
    app("SUPER + Return", "kitty", "Terminal")
    app("SUPER + D", "fuzzel", "Applications")
    app("SUPER + Space", "fuzzel", "Applications")
    app("SUPER + E", "xdg-open \"$HOME\"", "Home folder")
    app("SUPER + L", "hyprlock", "Lock")
    app("SUPER + CTRL + R", "hyprctl reload", "Reload configuration")
    app("Print", "grim", "Screenshot")
    app("SHIFT + Print", 'area=$(slurp) && grim -g "$area" - | wl-copy -t image/png', "Copy region")
    app("XF86AudioRaiseVolume", "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", "Volume up")
    app("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", "Volume down")
    app("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", "Mute")
    app("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", "Mute microphone")
    app("XF86MonBrightnessUp", "brightnessctl set +5%", "Brightness up")
    app("XF86MonBrightnessDown", "brightnessctl set 5%-", "Brightness down")
    key("ALT + Tab", hl.dsp.window.cycle_next(), "Next window")
    key("ALT + SHIFT + Tab", hl.dsp.window.cycle_next({next=false}), "Previous window")
    key("ALT + F4", hl.dsp.window.close(), "Close window")
    key("SUPER + Q", hl.dsp.window.close(), "Close window")
    key("SUPER + F", hl.dsp.window.fullscreen({mode="fullscreen"}), "Fullscreen")
    key("SUPER + V", hl.dsp.window.float({action="toggle"}), "Floating")
    key("SUPER + mouse:272", hl.dsp.window.drag(), "Drag", {mouse=true})
    key("SUPER + mouse:273", hl.dsp.window.resize(), "Resize", {mouse=true})
    for _,direction in ipairs({"left","right","up","down"}) do
        key("SUPER + "..direction, hl.dsp.focus({direction=direction}), "Focus "..direction)
        key("SUPER + SHIFT + "..direction, hl.dsp.window.move({direction=direction}), "Move "..direction)
    end
    for i=1,10 do
        local digit=tostring(i%10)
        key("SUPER + "..digit, hl.dsp.focus({workspace=i}), "Workspace "..i)
        key("SUPER + SHIFT + "..digit, hl.dsp.window.move({workspace=i}), "Move to workspace "..i)
    end
    if standalone then
        app("SUPER + SHIFT + E", [[printf 'Cancel\nLog out\n' | fuzzel --dmenu | grep -qx 'Log out' && hyprctl dispatch 'hl.dsp.exit()']], "Confirm logout")
    else
        app("SUPER + CTRL + ALT + R", "hics-session restart", "Restart hics")
    end
end
