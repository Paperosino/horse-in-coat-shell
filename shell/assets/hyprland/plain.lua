-- Self-contained emergency session. Do not load the user's broken configuration.
hl.monitor({output="",mode="preferred",position="auto",scale="auto"})
hl.config({input={kb_layout="us,ru",kb_options="grp:alt_shift_toggle"}})
local root = os.getenv("HICS_DATA_DIR") or os.getenv("HYPRSTACK_DATA_DIR") or "/usr/share/hics"
local install = dofile(root.."/shell/assets/hyprland/plain-bindings.lua")
install(hl.bind,true)
