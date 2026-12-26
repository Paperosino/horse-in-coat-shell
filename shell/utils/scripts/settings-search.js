.pragma library

// Static metadata: searching never creates hidden pages or starts their services.
var catalogue = [
  {"page": 5, "subpages": [], "path": ["Audio"], "label": "On-screen indicators", "context": "", "target": "audioIndicators", "match": "", "keywords": "OSD volume brightness microphone hide delay громкость яркость микрофон индикаторы задержка скрытия"},
  {"page": 3, "subpages": [], "path": ["Network", "VPN"], "label": "VPN", "context": "", "target": "networkVpnSection", "match": "", "keywords": "OpenVPN WireGuard PPTP L2TP IPsec VPNC OpenConnect Fortinet SSH DNS \u043c\u0430\u0440\u0448\u0440\u0443\u0442\u044b \u0441\u0435\u0442\u044c"},
  {"page": 3, "subpages": [8], "path": ["Network", "VPN"], "label": "VPN plugins", "context": "", "target": "", "match": "", "keywords": "NetworkManager \u043f\u043b\u0430\u0433\u0438\u043d\u044b \u0443\u0441\u0442\u0430\u043d\u043e\u0432\u043a\u0430"},
  {"page": 3, "subpages": [], "path": ["Network", "VPN"], "label": "VPN connection", "context": "", "target": "networkVpnSection", "match": "", "keywords": "IPv4 IPv6 DNS \u043c\u0430\u0440\u0448\u0440\u0443\u0442\u044b \u0441\u0435\u0440\u0442\u0438\u0444\u0438\u043a\u0430\u0442\u044b peers \u043a\u043b\u044e\u0447\u0438"},

  {
    "page": 0,
    "subpages": [],
    "path": [
      "Customisation"
    ],
    "label": "Customisation",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Display wallpaper",
    "context": "",
    "target": "",
    "match": "Display wallpaper",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Transparency",
    "context": "",
    "target": "appearanceTransparency",
    "match": "Transparency",
    "keywords": "Base %1, layers %2"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Opacity",
    "context": "",
    "target": "appearanceOpacity",
    "match": "Opacity",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Blur",
    "context": "",
    "target": "appearanceBlur",
    "match": "Blur",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Desktop frame in tiling mode",
    "context": "",
    "target": "appearanceDesktopFrame",
    "match": "Desktop frame in tiling mode",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Gaps in tiling mode",
    "context": "",
    "target": "appearanceTilingGaps",
    "match": "Gaps in tiling mode",
    "keywords": "Toggle with Win+G"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Switch windows on hover in tiling mode",
    "context": "",
    "target": "",
    "match": "Switch windows on hover in tiling mode",
    "keywords": "When disabled, hover a partly hidden window or the screen edge, then click the arrow to switch."
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Middle-click autoscroll",
    "context": "",
    "target": "appearanceAutoscroll",
    "match": "Middle-click autoscroll",
    "keywords": "Hold the wheel briefly, then move. Short clicks keep tab and link actions; Esc stops."
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Window border width",
    "context": "",
    "target": "appearanceFocusBorderWidth",
    "match": "Window border width",
    "keywords": "Scrolling mode only; 0 hides the window border"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Window border colour",
    "context": "",
    "target": "appearanceFocusBorderColor",
    "match": "Window border colour",
    "keywords": "Scrolling mode; choose a colour from the current scheme independently of the theme accent"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Window corner rounding",
    "context": "",
    "target": "appearanceWindowRounding",
    "match": "Window corner rounding",
    "keywords": "Radius in pixels; 0 makes window corners square"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Dark theme",
    "context": "",
    "target": "appearanceDarkTheme",
    "match": "Dark theme",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Inner gaps",
    "context": "",
    "target": "appearanceGapsIn",
    "match": "Inner gaps",
    "keywords": "Padding on each side of a tiled window, in pixels"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Outer gaps",
    "context": "",
    "target": "appearanceGapsOut",
    "match": "Outer gaps",
    "keywords": "Padding at the workspace edges, in pixels; identical for every window count"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Window shadows",
    "context": "",
    "target": "appearanceWindowShadows",
    "match": "Window shadows",
    "keywords": "The same shadow for active and inactive windows"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Interface shadows",
    "context": "",
    "target": "appearanceUiShadows",
    "match": "Interface shadows",
    "keywords": "Panels, menus and desktop widgets"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Shadow size",
    "context": "",
    "target": "appearanceShadowSize",
    "match": "Shadow size",
    "keywords": "Pixels; 0 disables shadows"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Shadow intensity",
    "context": "",
    "target": "appearanceShadowOpacity",
    "match": "Shadow intensity",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Shell scale",
    "context": "",
    "target": "appearanceShellScale",
    "match": "Shell scale",
    "keywords": "Interface scale масштаб интерфейса Panel, menus, text and desktop widgets, in percent"
  },
  {
    "page": 0,
    "subpages": [
      1
    ],
    "path": [
      "Wallpaper & style",
      "Wallpapers"
    ],
    "label": "Wallpapers",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      3
    ],
    "path": [
      "Wallpaper & style",
      "Colours"
    ],
    "label": "Colours",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "Network",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "Wi-Fi",
    "context": "",
    "target": "",
    "match": "Wi-Fi",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [
      5
    ],
    "path": [
      "Network",
      "Show all networks (%1)"
    ],
    "label": "Show all networks (%1)",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [
      6
    ],
    "path": [
      "Network",
      "Saved networks"
    ],
    "label": "Saved networks",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [
      2
    ],
    "path": [
      "Network",
      "Add network"
    ],
    "label": "Add network",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "VPN",
    "context": "",
    "target": "",
    "match": "VPN",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "Add provider",
    "context": "",
    "target": "",
    "match": "Add provider",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [
      5
    ],
    "path": [
      "Network",
      "All networks"
    ],
    "label": "All networks",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [
      4
    ],
    "path": [
      "Network",
      "Add VPN"
    ],
    "label": "Add VPN",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 4,
    "subpages": [],
    "path": [
      "Bluetooth"
    ],
    "label": "Bluetooth",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 4,
    "subpages": [
      2
    ],
    "path": [
      "Bluetooth",
      "Pair new device"
    ],
    "label": "Pair new device",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 4,
    "subpages": [],
    "path": [
      "Bluetooth"
    ],
    "label": "Discoverable",
    "context": "bluetooth setting",
    "target": "",
    "match": "Discoverable",
    "keywords": "Allow nearby devices to find this one"
  },
  {
    "page": 4,
    "subpages": [],
    "path": [
      "Bluetooth"
    ],
    "label": "Pairable",
    "context": "bluetooth setting",
    "target": "",
    "match": "Pairable",
    "keywords": "Allow nearby devices to pair with this one"
  },
  {
    "page": 4,
    "subpages": [
      2
    ],
    "path": [
      "Bluetooth",
      "Bluetooth pairing"
    ],
    "label": "Bluetooth pairing",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Audio",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Output",
    "context": "audio output",
    "target": "",
    "match": "Output",
    "keywords": ""
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Muted",
    "context": "audio output muted",
    "target": "",
    "match": "Muted",
    "keywords": ""
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Input",
    "context": "audio input",
    "target": "",
    "match": "Input",
    "keywords": ""
  },
  {
    "page": 5,
    "subpages": [
      1
    ],
    "path": [
      "Audio",
      "App volumes"
    ],
    "label": "App volumes",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [],
    "path": [
      "Panels"
    ],
    "label": "Panels",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Dashboard",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Taskbar",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Launcher",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      4
    ],
    "path": [
      "Panels",
      "Sidebar"
    ],
    "label": "Sidebar",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Utilities",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Enabled",
    "context": "toggle label",
    "target": "",
    "match": "Enabled",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Show on hover",
    "context": "",
    "target": "",
    "match": "Show on hover",
    "keywords": "Reveal when the cursor reaches the screen edge"
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Show clock seconds",
    "context": "",
    "target": "",
    "match": "Show clock seconds",
    "keywords": "Display seconds for the clock in the main panel"
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Media",
    "context": "",
    "target": "",
    "match": "Media",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Performance",
    "context": "",
    "target": "",
    "match": "Performance",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Weather",
    "context": "",
    "target": "",
    "match": "Weather",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Weather settings",
    "context": "",
    "target": "dashboardWeatherSettings",
    "match": "Weather settings",
    "keywords": "City, automatic IP location and weather provider"
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Battery",
    "context": "",
    "target": "",
    "match": "Battery",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "GPU",
    "context": "",
    "target": "",
    "match": "GPU",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "CPU",
    "context": "",
    "target": "",
    "match": "CPU",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Memory",
    "context": "",
    "target": "",
    "match": "Memory",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Storage",
    "context": "",
    "target": "",
    "match": "Storage",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Network",
    "context": "",
    "target": "",
    "match": "Network",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      1
    ],
    "path": [
      "Panels",
      "Dashboard"
    ],
    "label": "Drag threshold",
    "context": "",
    "target": "",
    "match": "Drag threshold",
    "keywords": "Pixels dragged before the dashboard opens"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Persistent",
    "context": "",
    "target": "",
    "match": "Persistent",
    "keywords": "Keep the bar visible at all times"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Show on hover",
    "context": "",
    "target": "",
    "match": "Show on hover",
    "keywords": "Reveal the bar when the cursor reaches the screen edge"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Drag threshold",
    "context": "",
    "target": "",
    "match": "Drag threshold",
    "keywords": "Pixels dragged before the bar reveals"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Screen",
    "context": "",
    "target": "taskbarScreenSelector",
    "match": "Screen",
    "keywords": "Choose a screen to hide individual panel elements"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Notification centre",
    "context": "",
    "target": "taskbarElement_notifications",
    "match": "Notification centre",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Applications in stacking mode",
    "context": "",
    "target": "taskbarElement_tasks",
    "match": "Applications in stacking mode",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Workspaces",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Indicators, window icons"
  },
  {
    "page": 7,
    "subpages": [
      2,
      7
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Active window"
    ],
    "label": "Active window",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Title display, popout"
  },
  {
    "page": 7,
    "subpages": [
      2,
      8
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Tray"
    ],
    "label": "Tray",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "System tray icons"
  },
  {
    "page": 7,
    "subpages": [
      2,
      9
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Status icons"
    ],
    "label": "Status icons",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Visible indicators"
  },
  {
    "page": 7,
    "subpages": [
      2,
      10
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Clock"
    ],
    "label": "Clock",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Date, icon, background"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Workspaces",
    "context": "",
    "target": "",
    "match": "Workspaces",
    "keywords": "Scroll over the workspace indicator to switch workspaces"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Logo",
    "context": "",
    "target": "taskbarElement_logo",
    "match": "Logo",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Workspaces",
    "context": "",
    "target": "taskbarElement_workspaces",
    "match": "Workspaces",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Active window",
    "context": "",
    "target": "taskbarElement_activeWindow",
    "match": "Active window",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Tray",
    "context": "",
    "target": "taskbarElement_tray",
    "match": "Tray",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Clock",
    "context": "",
    "target": "taskbarElement_clock",
    "match": "Clock",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Status icons",
    "context": "",
    "target": "taskbarElement_statusIcons",
    "match": "Status icons",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      2
    ],
    "path": [
      "Panels",
      "Taskbar"
    ],
    "label": "Power button",
    "context": "",
    "target": "taskbarElement_power",
    "match": "Power button",
    "keywords": "Screen element visibility monitor hide"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Enabled",
    "context": "toggle label",
    "target": "",
    "match": "Enabled",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Show on hover",
    "context": "",
    "target": "",
    "match": "Show on hover",
    "keywords": "Reveal when the cursor reaches the screen edge"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Action prefix",
    "context": "",
    "target": "",
    "match": "Action prefix",
    "keywords": "Prefix used to run actions in the launcher"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Max items shown",
    "context": "",
    "target": "",
    "match": "Max items shown",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Max wallpapers",
    "context": "",
    "target": "",
    "match": "Max wallpapers",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Drag threshold",
    "context": "",
    "target": "",
    "match": "Drag threshold",
    "keywords": "Pixels dragged before the launcher opens"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Vim keybinds",
    "context": "",
    "target": "",
    "match": "Vim keybinds",
    "keywords": "Navigate results with Ctrl+hjkl"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Enable dangerous actions",
    "context": "",
    "target": "",
    "match": "Enable dangerous actions",
    "keywords": "Allow actions that shut down or log out"
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Apps",
    "context": "",
    "target": "",
    "match": "Apps",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Actions",
    "context": "",
    "target": "",
    "match": "Actions",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Schemes",
    "context": "",
    "target": "",
    "match": "Schemes",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Variants",
    "context": "",
    "target": "",
    "match": "Variants",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      3
    ],
    "path": [
      "Panels",
      "Launcher"
    ],
    "label": "Wallpapers",
    "context": "",
    "target": "",
    "match": "Wallpapers",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      4
    ],
    "path": [
      "Panels",
      "Sidebar"
    ],
    "label": "Enabled",
    "context": "toggle label",
    "target": "",
    "match": "Enabled",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      4
    ],
    "path": [
      "Panels",
      "Sidebar"
    ],
    "label": "Drag threshold",
    "context": "",
    "target": "",
    "match": "Drag threshold",
    "keywords": "Pixels dragged before the sidebar opens"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Enabled",
    "context": "toggle label",
    "target": "",
    "match": "Enabled",
    "keywords": "Show the utilities panel"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Keep awake",
    "context": "",
    "target": "",
    "match": "Keep awake",
    "keywords": "Show the idle inhibitor card"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Screen recorder",
    "context": "",
    "target": "",
    "match": "Screen recorder",
    "keywords": "Show the screen recorder card"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Quick toggles",
    "context": "",
    "target": "",
    "match": "Quick toggles",
    "keywords": "Show the quick toggles card"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Wi-Fi",
    "context": "",
    "target": "",
    "match": "Wi-Fi",
    "keywords": "Toggle wireless networking"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Bluetooth",
    "context": "",
    "target": "",
    "match": "Bluetooth",
    "keywords": "Toggle the Bluetooth adapter"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Microphone",
    "context": "",
    "target": "",
    "match": "Microphone",
    "keywords": "Mute or unmute the default source"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Settings",
    "context": "",
    "target": "",
    "match": "Settings",
    "keywords": "Open the settings window"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Game mode",
    "context": "",
    "target": "",
    "match": "Game mode",
    "keywords": "Toggle game mode"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "Do not disturb",
    "context": "",
    "target": "",
    "match": "Do not disturb",
    "keywords": "Silence notifications"
  },
  {
    "page": 7,
    "subpages": [
      5
    ],
    "path": [
      "Panels",
      "Utilities"
    ],
    "label": "VPN",
    "context": "",
    "target": "",
    "match": "VPN",
    "keywords": "Connect or disconnect the VPN"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Shown",
    "context": "bar workspaces",
    "target": "",
    "match": "Shown",
    "keywords": "Number of workspaces displayed"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Active indicator",
    "context": "bar workspaces",
    "target": "",
    "match": "Active indicator",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Active trail",
    "context": "bar workspaces",
    "target": "",
    "match": "Active trail",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Occupied background",
    "context": "bar workspaces",
    "target": "",
    "match": "Occupied background",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Show unoccupied",
    "context": "bar workspaces",
    "target": "",
    "match": "Show unoccupied",
    "keywords": "When disabled, hide only empty workspaces after the last occupied or active workspace"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Per monitor",
    "context": "bar workspaces",
    "target": "",
    "match": "Per monitor",
    "keywords": "Hide workspaces not on the current monitor"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Show windows",
    "context": "bar workspaces",
    "target": "",
    "match": "Show windows",
    "keywords": "Show icons of open windows on each workspace"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Windows on special workspaces",
    "context": "bar workspaces",
    "target": "",
    "match": "Windows on special workspaces",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Max window icons",
    "context": "bar workspaces",
    "target": "",
    "match": "Max window icons",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Workspace indicator",
    "context": "",
    "target": "workspaceIndicatorStyle",
    "match": "Workspace indicator",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Window icons",
    "context": "",
    "target": "workspaceIconStyle",
    "match": "Window icons",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Window icon size",
    "context": "",
    "target": "workspaceIconSize",
    "match": "Window icon size",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Active icon colour",
    "context": "",
    "target": "workspaceActiveIconColour",
    "match": "Active icon colour",
    "keywords": "Tinted icons and symbols; choose a colour from the current scheme"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Inactive icon colour",
    "context": "",
    "target": "workspaceInactiveIconColour",
    "match": "Inactive icon colour",
    "keywords": "Tinted icons and symbols; choose a colour from the current scheme"
  },
  {
    "page": 7,
    "subpages": [
      2,
      7
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Active window"
    ],
    "label": "Compact",
    "context": "taskbar active window layout",
    "target": "",
    "match": "Compact",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      7
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Active window"
    ],
    "label": "Inverted",
    "context": "taskbar active window: swap the title and class order",
    "target": "",
    "match": "Inverted",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      7
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Active window"
    ],
    "label": "Show on hover",
    "context": "",
    "target": "",
    "match": "Show on hover",
    "keywords": "Only show the active window title while hovering"
  },
  {
    "page": 7,
    "subpages": [
      2,
      7
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Active window"
    ],
    "label": "Popout on hover",
    "context": "",
    "target": "",
    "match": "Popout on hover",
    "keywords": "Show a window details popout when hovering"
  },
  {
    "page": 7,
    "subpages": [
      2,
      8
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Tray"
    ],
    "label": "Background",
    "context": "taskbar tray: draw a background behind the tray",
    "target": "",
    "match": "Background",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      8
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Tray"
    ],
    "label": "Recolour icons",
    "context": "",
    "target": "",
    "match": "Recolour icons",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      8
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Tray"
    ],
    "label": "Compact",
    "context": "taskbar tray layout",
    "target": "",
    "match": "Compact",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      8
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Tray"
    ],
    "label": "Popout on hover",
    "context": "",
    "target": "",
    "match": "Popout on hover",
    "keywords": "Show the tray menu popout when hovering"
  },
  {
    "page": 7,
    "subpages": [
      2,
      9
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Status icons"
    ],
    "label": "Popout on hover",
    "context": "",
    "target": "",
    "match": "Popout on hover",
    "keywords": "Show a details popout when hovering the status icons"
  },
  {
    "page": 7,
    "subpages": [
      2,
      10
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Clock"
    ],
    "label": "Background",
    "context": "taskbar clock: draw a background behind the clock",
    "target": "",
    "match": "Background",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      10
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Clock"
    ],
    "label": "Show date",
    "context": "",
    "target": "",
    "match": "Show date",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      10
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Clock"
    ],
    "label": "Show icon",
    "context": "",
    "target": "",
    "match": "Show icon",
    "keywords": ""
  },
  {
    "page": 7,
    "subpages": [
      2,
      10
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Clock"
    ],
    "label": "Show seconds",
    "context": "",
    "target": "",
    "match": "Show seconds",
    "keywords": ""
  },
  {
    "page": 9,
    "subpages": [],
    "path": [
      "Apps"
    ],
    "label": "Apps",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 9,
    "subpages": [
      1
    ],
    "path": [
      "Apps",
      "All apps"
    ],
    "label": "All apps",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Browse installed apps, set favourites and hidden"
  },
  {
    "page": 10,
    "subpages": [],
    "path": [
      "Services"
    ],
    "label": "Services",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Notifications",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "Notifications, toasts, timeouts"
  },
  {
    "page": 5,
    "subpages": [
      2
    ],
    "path": [
      "Audio",
      "Media & lyrics"
    ],
    "label": "Media refresh",
    "context": "",
    "target": "",
    "match": "Media refresh",
    "keywords": "How often the media position updates (ms)"
  },
  {
    "page": 10,
    "subpages": [],
    "path": [
      "Services"
    ],
    "label": "System stats refresh",
    "context": "",
    "target": "",
    "match": "System stats refresh",
    "keywords": "CPU, memory and GPU update interval (seconds)"
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "Wi-Fi rescan",
    "context": "",
    "target": "",
    "match": "Wi-Fi rescan",
    "keywords": "How often available networks are rescanned (seconds)"
  },
  {
    "page": 5,
    "subpages": [
      2
    ],
    "path": [
      "Audio",
      "Media & lyrics"
    ],
    "label": "Lyrics backend",
    "context": "",
    "target": "",
    "match": "Lyrics backend",
    "keywords": "Source used to fetch synced lyrics"
  },
  {
    "page": 5,
    "subpages": [
      2
    ],
    "path": [
      "Audio",
      "Media & lyrics"
    ],
    "label": "Default player",
    "context": "",
    "target": "",
    "match": "Default player",
    "keywords": "Preferred media player when several are open"
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Volume step",
    "context": "",
    "target": "",
    "match": "Volume step",
    "keywords": "Amount the volume changes per scroll (%)"
  },
  {
    "page": 1,
    "subpages": [],
    "path": [
      "Display"
    ],
    "label": "Brightness step",
    "context": "",
    "target": "",
    "match": "Brightness step",
    "keywords": "Amount the brightness changes per scroll (%)"
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Max volume",
    "context": "",
    "target": "",
    "match": "Max volume",
    "keywords": "Upper limit for output volume (%)"
  },
  {
    "page": 5,
    "subpages": [
      2
    ],
    "path": [
      "Audio",
      "Media & lyrics"
    ],
    "label": "Visualiser bars",
    "context": "",
    "target": "",
    "match": "Visualiser bars",
    "keywords": "Number of bars in the audio visualisers"
  },
  {
    "page": 0,
    "subpages": [],
    "path": [
      "Customisation"
    ],
    "label": "Smart colour scheme",
    "context": "",
    "target": "",
    "match": "Smart colour scheme",
    "keywords": "Derive theme mode and variant from the wallpaper"
  },
  {
    "page": 10,
    "subpages": [],
    "path": [
      "Services"
    ],
    "label": "GPU",
    "context": "",
    "target": "",
    "match": "GPU",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Show in fullscreen",
    "context": "",
    "target": "",
    "match": "Show in fullscreen",
    "keywords": "Whether notifications appear over fullscreen apps"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Expire automatically",
    "context": "",
    "target": "",
    "match": "Expire automatically",
    "keywords": "Dismiss notifications after their timeout"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Open expanded",
    "context": "",
    "target": "",
    "match": "Open expanded",
    "keywords": "Show notifications expanded by default"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Default timeout",
    "context": "",
    "target": "",
    "match": "Default timeout",
    "keywords": "Time before a notification dismisses (ms)"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Group preview count",
    "context": "",
    "target": "",
    "match": "Group preview count",
    "keywords": "Notifications shown per group before collapsing"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Visible toasts",
    "context": "",
    "target": "",
    "match": "Visible toasts",
    "keywords": "Maximum number of toasts shown at once"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Charging changes",
    "context": "",
    "target": "",
    "match": "Charging changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Game mode changes",
    "context": "",
    "target": "",
    "match": "Game mode changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Do not disturb changes",
    "context": "",
    "target": "",
    "match": "Do not disturb changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Audio output changes",
    "context": "",
    "target": "",
    "match": "Audio output changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Audio input changes",
    "context": "",
    "target": "",
    "match": "Audio input changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Caps lock changes",
    "context": "",
    "target": "",
    "match": "Caps lock changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Num lock changes",
    "context": "",
    "target": "",
    "match": "Num lock changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Keyboard layout changes",
    "context": "",
    "target": "",
    "match": "Keyboard layout changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "VPN changes",
    "context": "",
    "target": "",
    "match": "VPN changes",
    "keywords": ""
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Now playing",
    "context": "",
    "target": "",
    "match": "Now playing",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Language & region",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "UI language",
    "context": "",
    "target": "uiLanguage",
    "match": "UI language",
    "keywords": "The language used in the shell UI"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Enable weather",
    "context": "",
    "target": "weatherEnabled",
    "match": "Enable weather",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Weather provider",
    "context": "",
    "target": "weatherProvider",
    "match": "Weather provider",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Backup weather provider",
    "context": "",
    "target": "weatherBackupProvider",
    "match": "Backup weather provider",
    "keywords": "MET Norway Open-Meteo wttr.in резерв погода"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Weather location",
    "context": "",
    "target": "weatherLocation",
    "match": "Weather location",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Filter by country",
    "context": "",
    "target": "weatherCountry",
    "match": "Filter by country",
    "keywords": "Enter a name and select a city from the results"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Weather city",
    "context": "",
    "target": "weatherCitySearch",
    "match": "Weather city",
    "keywords": "Enter a name and select a city from the results"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Refresh weather",
    "context": "",
    "target": "weatherRefresh",
    "match": "Refresh weather",
    "keywords": ""
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Temperature",
    "context": "",
    "target": "",
    "match": "Temperature",
    "keywords": "Units for weather temperatures"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "System temperatures",
    "context": "",
    "target": "",
    "match": "System temperatures",
    "keywords": "Units for CPU and GPU temperatures"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Data sizes",
    "context": "",
    "target": "",
    "match": "Data sizes",
    "keywords": "Units for data sizes and network speeds"
  },
  {
    "page": 12,
    "subpages": [],
    "path": [
      "Language & region"
    ],
    "label": "Clock format",
    "context": "",
    "target": "",
    "match": "Clock format",
    "keywords": "How times are shown across the shell"
  },
  {
    "page": 13,
    "subpages": [],
    "path": [
      "Keyboard shortcuts"
    ],
    "label": "Keyboard shortcuts",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 16,
    "subpages": [],
    "path": [
      "About"
    ],
    "label": "About",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 1,
    "subpages": [],
    "path": [
      "Display"
    ],
    "label": "Display",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Windows & workspaces",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 8,
    "subpages": [],
    "path": [
      "Dock"
    ],
    "label": "Dock",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 11,
    "subpages": [],
    "path": [
      "Power & lock"
    ],
    "label": "Power & lock",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 6,
    "subpages": [],
    "path": [
      "Keyboard"
    ],
    "label": "Keyboard",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 14,
    "subpages": [],
    "path": [
      "Plugins"
    ],
    "label": "Plugins",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 15,
    "subpages": [],
    "path": [
      "AI assistant"
    ],
    "label": "AI assistant",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Pointer sensitivity",
    "context": "",
    "target": "system_input.sensitivity",
    "match": "Pointer sensitivity",
    "keywords": "input.sensitivity"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Acceleration profile",
    "context": "",
    "target": "system_input.accel_profile",
    "match": "Acceleration profile",
    "keywords": "input.accel_profile"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Natural scrolling",
    "context": "",
    "target": "system_input.natural_scroll",
    "match": "Natural scrolling",
    "keywords": "input.natural_scroll"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Left-handed mouse",
    "context": "",
    "target": "system_input.left_handed",
    "match": "Left-handed mouse",
    "keywords": "input.left_handed"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Mouse scroll speed",
    "context": "",
    "target": "system_input.scroll_factor",
    "match": "Mouse scroll speed",
    "keywords": "input.scroll_factor"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Scroll method",
    "context": "",
    "target": "system_input.scroll_method",
    "match": "Scroll method",
    "keywords": "input.scroll_method"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Scroll button code",
    "context": "",
    "target": "system_input.scroll_button",
    "match": "Scroll button code",
    "keywords": "input.scroll_button"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Lock scroll button",
    "context": "",
    "target": "system_input.scroll_button_lock",
    "match": "Lock scroll button",
    "keywords": "input.scroll_button_lock"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Natural touchpad scrolling",
    "context": "",
    "target": "system_input.touchpad.natural_scroll",
    "match": "Natural touchpad scrolling",
    "keywords": "input.touchpad.natural_scroll"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Tap to click",
    "context": "",
    "target": "system_input.touchpad.tap-to-click",
    "match": "Tap to click",
    "keywords": "input.touchpad.tap-to-click"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Tap and drag",
    "context": "",
    "target": "system_input.touchpad.tap-and-drag",
    "match": "Tap and drag",
    "keywords": "input.touchpad.tap-and-drag"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Drag lock",
    "context": "",
    "target": "system_input.touchpad.drag_lock",
    "match": "Drag lock",
    "keywords": "input.touchpad.drag_lock"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Disable while typing",
    "context": "",
    "target": "system_input.touchpad.disable_while_typing",
    "match": "Disable while typing",
    "keywords": "input.touchpad.disable_while_typing"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Touchpad scroll speed",
    "context": "",
    "target": "system_input.touchpad.scroll_factor",
    "match": "Touchpad scroll speed",
    "keywords": "input.touchpad.scroll_factor"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Click with two or three fingers",
    "context": "",
    "target": "system_input.touchpad.clickfinger_behavior",
    "match": "Click with two or three fingers",
    "keywords": "input.touchpad.clickfinger_behavior"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Middle button emulation",
    "context": "",
    "target": "system_input.touchpad.middle_button_emulation",
    "match": "Middle button emulation",
    "keywords": "input.touchpad.middle_button_emulation"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Tap button mapping",
    "context": "",
    "target": "system_input.touchpad.tap_button_map",
    "match": "Tap button mapping",
    "keywords": "input.touchpad.tap_button_map"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Reverse horizontal movement",
    "context": "",
    "target": "system_input.touchpad.flip_x",
    "match": "Reverse horizontal movement",
    "keywords": "input.touchpad.flip_x"
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Reverse vertical movement",
    "context": "",
    "target": "system_input.touchpad.flip_y",
    "match": "Reverse vertical movement",
    "keywords": "input.touchpad.flip_y"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Focus floating windows on hover",
    "context": "",
    "target": "system_input.float_switch_override_focus",
    "match": "Focus floating windows on hover",
    "keywords": "input.float_switch_override_focus"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Focus requested windows",
    "context": "",
    "target": "system_misc.focus_on_activate",
    "match": "Focus requested windows",
    "keywords": "misc.focus_on_activate"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "New windows over fullscreen",
    "context": "",
    "target": "system_misc.new_window_takes_over_fullscreen",
    "match": "New windows over fullscreen",
    "keywords": "misc.new_window_takes_over_fullscreen"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Focus monitor under pointer",
    "context": "",
    "target": "system_misc.mouse_move_focuses_monitor",
    "match": "Focus monitor under pointer",
    "keywords": "misc.mouse_move_focuses_monitor"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Close empty special workspace",
    "context": "",
    "target": "system_misc.close_special_on_empty",
    "match": "Close empty special workspace",
    "keywords": "misc.close_special_on_empty"
  },
  {
    "page": 2,
    "subpages": [],
    "path": ["Windows & workspaces", "Workspace navigation"],
    "label": "Follow windows moved to an adjacent workspace",
    "context": "",
    "target": "followWorkspaceMove",
    "match": "",
    "keywords": "send move window follow next previous desktop перенос окна без перехода остаться рабочий стол переключение фокус"
  },
  {
    "page": 2,
    "subpages": [],
    "path": ["Windows & workspaces", "Workspace navigation"],
    "label": "Limit Alt+Tab to the current workspace",
    "context": "",
    "target": "switcherCurrentWorkspace",
    "match": "",
    "keywords": "alt tab alt+tab window switcher stacking current desktop переключение окон текущий рабочий стол альт таб стакинг"
  },
  {
    "page": 2,
    "subpages": [],
    "path": ["Windows & workspaces", "Window resizing"],
    "label": "Remember Picture-in-Picture size and position",
    "context": "",
    "target": "pipRemember",
    "match": "",
    "keywords": "pip picture in picture video floating position картинка в картинке видео поверх окон размер положение"
  },
  {
    "page": 2,
    "subpages": [],
    "path": ["Windows & workspaces", "Window resizing"],
    "label": "Suggest other windows after snapping in stacking mode",
    "context": "",
    "target": "stackSnapAssist",
    "match": "",
    "keywords": "snap assist stacking стакинг привязка подсказки края углы подбор окон"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Resize from window borders",
    "context": "",
    "target": "system_general.resize_on_border",
    "match": "Resize from window borders",
    "keywords": "general.resize_on_border"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Border resize grab area",
    "context": "",
    "target": "system_general.extend_border_grab_area",
    "match": "Border resize grab area",
    "keywords": "general.extend_border_grab_area"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Resize cursor on borders",
    "context": "",
    "target": "system_general.hover_icon_on_border",
    "match": "Resize cursor on borders",
    "keywords": "general.hover_icon_on_border"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Allow workspace cycles",
    "context": "",
    "target": "system_binds.allow_workspace_cycles",
    "match": "Allow workspace cycles",
    "keywords": "binds.allow_workspace_cycles"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Return to previous workspace",
    "context": "",
    "target": "system_binds.workspace_back_and_forth",
    "match": "Return to previous workspace",
    "keywords": "binds.workspace_back_and_forth"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Keep cursor position on focus change",
    "context": "",
    "target": "system_cursor.no_warps",
    "match": "Keep cursor position on focus change",
    "keywords": "cursor.no_warps"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Hide cursor after seconds (0 disables)",
    "context": "",
    "target": "system_cursor.inactive_timeout",
    "match": "Hide cursor after seconds (0 disables)",
    "keywords": "cursor.inactive_timeout"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Hide cursor while typing",
    "context": "",
    "target": "system_cursor.hide_on_key_press",
    "match": "Hide cursor while typing",
    "keywords": "cursor.hide_on_key_press"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Hide cursor for touch input",
    "context": "",
    "target": "system_cursor.hide_on_touch",
    "match": "Hide cursor for touch input",
    "keywords": "cursor.hide_on_touch"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Cursor zoom",
    "context": "",
    "target": "system_cursor.zoom_factor",
    "match": "Cursor zoom",
    "keywords": "cursor.zoom_factor"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Rigid cursor zoom",
    "context": "",
    "target": "system_cursor.zoom_rigid",
    "match": "Rigid cursor zoom",
    "keywords": "cursor.zoom_rigid"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Warp on workspace change",
    "context": "",
    "target": "system_cursor.warp_on_change_workspace",
    "match": "Warp on workspace change",
    "keywords": "cursor.warp_on_change_workspace"
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Cursor edge padding",
    "context": "",
    "target": "system_cursor.hotspot_padding",
    "match": "Cursor edge padding",
    "keywords": "cursor.hotspot_padding"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Workspace swipe distance",
    "context": "",
    "target": "system_gestures.workspace_swipe_distance",
    "match": "Workspace swipe distance",
    "keywords": "gestures.workspace_swipe_distance"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Invert workspace swipe",
    "context": "",
    "target": "system_gestures.workspace_swipe_invert",
    "match": "Invert workspace swipe",
    "keywords": "gestures.workspace_swipe_invert"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Continuous workspace swipe",
    "context": "",
    "target": "system_gestures.workspace_swipe_forever",
    "match": "Continuous workspace swipe",
    "keywords": "gestures.workspace_swipe_forever"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Create workspaces by swipe",
    "context": "",
    "target": "system_gestures.workspace_swipe_create_new",
    "match": "Create workspaces by swipe",
    "keywords": "gestures.workspace_swipe_create_new"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Swipe cancel ratio",
    "context": "",
    "target": "system_gestures.workspace_swipe_cancel_ratio",
    "match": "Swipe cancel ratio",
    "keywords": "gestures.workspace_swipe_cancel_ratio"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Forced swipe speed",
    "context": "",
    "target": "system_gestures.workspace_swipe_min_speed_to_force",
    "match": "Forced swipe speed",
    "keywords": "gestures.workspace_swipe_min_speed_to_force"
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Touchscreen workspace swipe",
    "context": "",
    "target": "system_gestures.workspace_swipe_touch",
    "match": "Touchscreen workspace swipe",
    "keywords": "gestures.workspace_swipe_touch"
  },
  {
    "page": 1,
    "subpages": [],
    "path": [
      "Display"
    ],
    "label": "Unscaled XWayland applications",
    "context": "",
    "target": "system_xwayland.force_zero_scaling",
    "match": "Unscaled XWayland applications",
    "keywords": "xwayland.force_zero_scaling"
  },
  {
    "page": 1,
    "subpages": [],
    "path": [
      "Display"
    ],
    "label": "Variable frame rendering",
    "context": "",
    "target": "system_misc.vfr",
    "match": "Variable frame rendering",
    "keywords": "misc.vfr"
  },
  {
    "page": 21,
    "subpages": [],
    "path": [
      "Mouse"
    ],
    "label": "Mouse",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 22,
    "subpages": [],
    "path": [
      "Touchpad"
    ],
    "label": "Touchpad",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 6,
    "subpages": [
      4
    ],
    "path": [
      "Keyboard",
      "Cursor"
    ],
    "label": "Cursor",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 6,
    "subpages": [
      5
    ],
    "path": [
      "Keyboard",
      "Gestures"
    ],
    "label": "Gestures",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      4
    ],
    "path": [
      "Wallpaper & style",
      "Themes & automation"
    ],
    "label": "Themes & automation",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      5
    ],
    "path": [
      "Wallpaper & style",
      "Live wallpapers"
    ],
    "label": "Live wallpapers",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      4
    ],
    "path": [
      "Wallpaper & style",
      "Theme schedule"
    ],
    "label": "Theme schedule",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      5
    ],
    "path": [
      "Wallpaper & style",
      "Wallpaper rotation"
    ],
    "label": "Wallpaper rotation",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 26,
    "subpages": [],
    "path": [
      "Autostart"
    ],
    "label": "Autostart",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 10,
    "subpages": [
      2
    ],
    "path": [
      "Services",
      "User services and timers"
    ],
    "label": "User services and timers",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 0,
    "subpages": [
      6
    ],
    "path": [
      "Customisation",
      "Application icons"
    ],
    "label": "Application icons",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "GTK Qt5 Qt6 Flatpak icon theme значки иконки"
  },
  {
    "page": 0,
    "subpages": [
      7
    ],
    "path": [
      "Customisation",
      "Cursor appearance"
    ],
    "label": "Cursor appearance",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "GTK Qt5 Qt6 Flatpak X11 Wayland cursor mouse курсор указатель"
  },
  {
    "page": 0,
    "subpages": [
      8
    ],
    "path": [
      "Customisation",
      "Shell appearance"
    ],
    "label": "Shell appearance",
    "context": "",
    "target": "",
    "match": "",
    "keywords": "blur opacity borders shadows scale"
  },
  {
    "page": 7,
    "subpages": [
      12
    ],
    "path": [
      "Panels",
      "Statusbar layout"
    ],
    "label": "Statusbar layout",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 27,
    "subpages": [],
    "path": [
      "Default applications"
    ],
    "label": "Default applications",
    "context": "",
    "target": "",
    "match": "",
    "keywords": ""
  },
  {
    "page": 3,
    "subpages": [],
    "path": [
      "Network"
    ],
    "label": "Wi-Fi hotspot",
    "context": "",
    "target": "",
    "match": "Wi-Fi hotspot",
    "keywords": "hotspot internet password adapter точка доступа раздача"
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Microphone test",
    "context": "",
    "target": "",
    "match": "Microphone test",
    "keywords": "microphone input level микрофон проверка"
  },
  {
    "page": 5,
    "subpages": [],
    "path": [
      "Audio"
    ],
    "label": "Device profiles",
    "context": "",
    "target": "",
    "match": "Device profiles",
    "keywords": "audio profile bluetooth звук профиль"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Encrypted volumes",
    "context": "",
    "target": "",
    "match": "Encrypted volumes",
    "keywords": "luks encryption passphrase шифрование пароль"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Safely remove drives",
    "context": "",
    "target": "",
    "match": "Safely remove drives",
    "keywords": "usb eject извлечение накопитель"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Open newly connected volumes",
    "context": "",
    "target": "",
    "match": "Open newly connected volumes",
    "keywords": "automount автомонтирование"
  },
  {
    "page": 18,
    "subpages": [],
    "path": [
      "Accessibility"
    ],
    "label": "Accessibility",
    "context": "",
    "target": "",
    "match": "Accessibility",
    "keywords": "contrast keyboard scale motion доступность контраст анимации"
  },
  {
    "page": 18,
    "subpages": [],
    "path": [
      "Accessibility"
    ],
    "label": "High contrast",
    "context": "",
    "target": "",
    "match": "High contrast",
    "keywords": "контраст"
  },
  {
    "page": 18,
    "subpages": [],
    "path": [
      "Accessibility"
    ],
    "label": "Reduce motion",
    "context": "",
    "target": "reduceMotion",
    "match": "Reduce motion",
    "keywords": "анимации"
  },
  {
    "page": 19,
    "subpages": [],
    "path": [
      "Screen capture & sharing"
    ],
    "label": "Screen capture & sharing",
    "context": "",
    "target": "",
    "match": "Screen capture & sharing",
    "keywords": "recording portal screen window запись демонстрация экран"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Application rules",
    "context": "",
    "target": "",
    "match": "Application rules",
    "keywords": "notifications blocked silent уведомления правила приложения"
  },
  {
    "page": 20,
    "subpages": [],
    "path": [
      "Notifications"
    ],
    "label": "Pause popups for 30 minutes",
    "context": "",
    "target": "",
    "match": "Pause popups for 30 minutes",
    "keywords": "dnd snooze уведомления пауза тишина"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Infinite canvas",
    "context": "",
    "target": "",
    "match": "Infinite canvas",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Overview zoom",
    "context": "",
    "target": "",
    "match": "Overview zoom",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Minimum zoom",
    "context": "",
    "target": "",
    "match": "Minimum zoom",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Maximum zoom",
    "context": "",
    "target": "",
    "match": "Maximum zoom",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Zoom step",
    "context": "",
    "target": "",
    "match": "Zoom step",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Pan sensitivity",
    "context": "",
    "target": "",
    "match": "Pan sensitivity",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "New window spacing",
    "context": "",
    "target": "",
    "match": "New window spacing",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Show canvas grid",
    "context": "",
    "target": "",
    "match": "Show canvas grid",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Snap windows to grid",
    "context": "",
    "target": "",
    "match": "Snap windows to grid",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Grid step",
    "context": "",
    "target": "",
    "match": "Grid step",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Show canvas minimap",
    "context": "",
    "target": "",
    "match": "Show canvas minimap",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Remember canvas positions",
    "context": "",
    "target": "",
    "match": "Remember canvas positions",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Fit all windows",
    "context": "",
    "target": "",
    "match": "Fit all windows",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Arrange canvas windows",
    "context": "",
    "target": "",
    "match": "Arrange canvas windows",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Undo canvas action",
    "context": "",
    "target": "",
    "match": "Undo canvas action",
    "keywords": "canvas холст"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Layout mode",
    "context": "",
    "target": "",
    "match": "Layout mode",
    "keywords": "tiling scrolling stacking canvas тайлинг скроллинг стакинг холст"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Drag smoothing (ms)",
    "context": "",
    "target": "",
    "match": "Drag smoothing (ms)",
    "keywords": "tiling scrolling stacking canvas тайлинг скроллинг стакинг холст"
  },
  {
    "page": 2,
    "subpages": [],
    "path": [
      "Windows & workspaces"
    ],
    "label": "Overview animation duration (ms)",
    "context": "",
    "target": "",
    "match": "Overview animation duration (ms)",
    "keywords": "tiling scrolling stacking canvas тайлинг скроллинг стакинг холст"
  },
  {
    "page": 7,
    "subpages": [
      2,
      6
    ],
    "path": [
      "Panels",
      "Taskbar",
      "Workspaces"
    ],
    "label": "Hide all empty workspace indicators",
    "context": "",
    "target": "",
    "match": "Hide all empty workspace indicators",
    "keywords": "unused dots пустые точки"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Focus canvas windows on hover",
    "context": "",
    "target": "",
    "match": "Focus canvas windows on hover",
    "keywords": "canvas холст масштаб фокус"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Zoom in",
    "context": "",
    "target": "",
    "match": "Zoom in",
    "keywords": "canvas холст масштаб фокус"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Zoom out",
    "context": "",
    "target": "",
    "match": "Zoom out",
    "keywords": "canvas холст масштаб фокус"
  },
  {
    "page": 2,
    "subpages": [
      1
    ],
    "path": [
      "Windows & workspaces",
      "Infinite canvas"
    ],
    "label": "Reset zoom",
    "context": "",
    "target": "",
    "match": "Reset zoom",
    "keywords": "canvas холст масштаб фокус"
  },
  {
    "page": 23,
    "subpages": [],
    "path": [
      "Printers"
    ],
    "label": "Printers",
    "context": "",
    "target": "",
    "match": "Printers",
    "keywords": "cups ipp очередь печать принтер"
  },
  {
    "page": 23,
    "subpages": [],
    "path": [
      "Printers"
    ],
    "label": "Add IPP printer",
    "context": "",
    "target": "",
    "match": "Add IPP printer",
    "keywords": "ip адрес добавить принтер драйвер"
  },
  {
    "page": 23,
    "subpages": [],
    "path": [
      "Printers"
    ],
    "label": "Your print jobs",
    "context": "",
    "target": "",
    "match": "Your print jobs",
    "keywords": "задания очередь отмена печать"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Storage",
    "context": "",
    "target": "",
    "match": "Storage",
    "keywords": "disk usb filesystem накопитель диск том подключить"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Mount volume",
    "context": "",
    "target": "",
    "match": "Mount volume",
    "keywords": "disk usb filesystem накопитель диск том подключить"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Unmount volume",
    "context": "",
    "target": "",
    "match": "Unmount volume",
    "keywords": "disk usb filesystem накопитель диск том подключить"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Available space",
    "context": "",
    "target": "",
    "match": "Available space",
    "keywords": "disk usb filesystem накопитель диск том подключить"
  },
  {
    "page": 25,
    "subpages": [],
    "path": [
      "Date & time"
    ],
    "label": "Date & time",
    "context": "",
    "target": "",
    "match": "Date & time",
    "keywords": "clock timezone ntp время часы пояс дата"
  },
  {
    "page": 25,
    "subpages": [],
    "path": [
      "Date & time"
    ],
    "label": "Time zone",
    "context": "",
    "target": "",
    "match": "Time zone",
    "keywords": "clock timezone ntp время часы пояс дата"
  },
  {
    "page": 25,
    "subpages": [],
    "path": [
      "Date & time"
    ],
    "label": "Automatic network time",
    "context": "",
    "target": "",
    "match": "Automatic network time",
    "keywords": "clock timezone ntp время часы пояс дата"
  },
  {
    "page": 25,
    "subpages": [],
    "path": [
      "Date & time"
    ],
    "label": "Set time manually",
    "context": "",
    "target": "",
    "match": "Set time manually",
    "keywords": "clock timezone ntp время часы пояс дата"
  },
  {
    "page": 11,
    "subpages": [],
    "path": [
      "Power & lock"
    ],
    "label": "Power profile",
    "context": "",
    "target": "",
    "match": "Power profile",
    "keywords": "performance balanced saver энергопотребление производительность"
  },
  {
    "page": 24,
    "subpages": [],
    "path": [
      "Storage"
    ],
    "label": "Settings, health & maintenance",
    "context": "",
    "target": "",
    "match": "Settings, health & maintenance",
    "keywords": "SMART S.M.A.R.T. trim defragment mount startup автомонтирование загрузка диск дефрагментация температура износ readonly noexec nosuid"
  }
];







catalogue.push({page:20,subpages:[],path:["Notifications"],label:"Open application on click",context:"",target:"",match:"Open application on click",keywords:"focus canvas window уведомления окно холст переход чат"});

catalogue.push({page:29,subpages:[],path:["Clipboard history"],label:"Privacy and exclusions",context:"",target:"",match:"Clipboard history",keywords:"clipboard history pin unpin expiry retention password privacy буфер обмена история закрепить очистка секрет срок хранения исключения"});
catalogue.push({page:13,subpages:[],path:["Keyboard shortcuts"],label:"Record combination",context:"",target:"",match:"Keyboard shortcuts",keywords:"keybind shortcut keyboard record conflict reset export клавиши сочетания запись конфликт сброс"});
catalogue.push({page:30,subpages:[],path:["Session recovery"],label:"Session recovery",context:"",target:"",match:"Session recovery",keywords:"session recovery restore autosave checkpoint GNOME KDE XDG восстановление сессии снимок автосохранение приложения рабочие столы"});
catalogue.push({page:1,subpages:[],path:["Display"],label:"Display",context:"",target:"",match:"",keywords:"monitor screen resolution refresh rate rotation scale arrangement display разрешение частота экран монитор"});
catalogue.push({page:39,subpages:[],path:["Passwords & keys"],label:"Passwords & keys",context:"",target:"",match:"",keywords:"password secret key vault keyring пароль ключ хранилище"});
catalogue.push({page:40,subpages:[],path:["Background operations"],label:"Background operations",context:"",target:"",match:"",keywords:"background operations progress cancel задачи прогресс отмена"});
catalogue.push({page:41,subpages:[],path:["Backup & restore"],label:"Backup & restore",context:"",target:"",match:"",keywords:"backup restore snapshot files резервная копия восстановление снимок"});
catalogue.push({page:42,subpages:[],path:["File search"],label:"File search",context:"",target:"",match:"",keywords:"file search folder directory documents поиск файлов папки документы"});
catalogue.push({page:43,subpages:[],path:["Presentation mode"],label:"Presentation mode",context:"",target:"",match:"",keywords:"presentation screen privacy режим презентации экран"});
catalogue.push({page:44,subpages:[],path:["Performance & games"],label:"Performance & games",context:"",target:"",match:"",keywords:"performance games gaming game mode производительность игры игровой режим"});
catalogue.push({page:45,subpages:[],path:["Focus & breaks"],label:"Focus & breaks",context:"",target:"",match:"",keywords:"focus breaks timer awake концентрация перерыв таймер не спать"});
catalogue.push({page:46,subpages:[],path:["File manager integration"],label:"File manager integration",context:"",target:"",match:"",keywords:"file manager folder directory archives nautilus dolphin файловый менеджер папки архивы"});
catalogue.push({page:47,subpages:[],path:["Users & sign-in"],label:"Users & sign-in",context:"",target:"",match:"",keywords:"users account sign in login password fingerprint пользователь учетная запись вход пароль отпечаток"});
catalogue.push({page:48,subpages:[],path:["Device firmware"],label:"Device firmware",context:"",target:"",match:"",keywords:"firmware update devices прошивка обновление устройства"});
catalogue.push({page:49,subpages:[],path:["Graphics tablets & pens"],label:"Graphics tablets & pens",context:"",target:"",match:"",keywords:"graphics tablet stylus pen планшет перо стилус"});
catalogue.push({page:50,subpages:[],path:["Display colour profiles"],label:"Display colour profiles",context:"",target:"",match:"",keywords:"display colour color profile icc colord цвет профиль монитора"});

// End catalogue

var aliases = [
    // Common names, abbreviations and inflected Russian stems. Each expansion
    // searches the existing catalogue; it does not create a separate route.
    ["скриншот", "screenshot"], ["снимокэкрана", "screenshot"], ["скрин", "screenshot"],
    ["записьэкрана", "recorder"], ["видеозапис", "recorder"], ["захват", "capture"],
    ["скринкаст", "record"], ["стрим", "capture"],
    ["диспле", "display"], ["дисплей", "display"], ["подсветк", "brightness"],
    ["разрешен", "resolution"], ["развертк", "refresh"], ["гц", "refresh"],
    ["частотакадров", "refresh"], ["герцовк", "refresh"], ["ориентац", "rotation"],
    ["поворот", "rotation"], ["отражен", "mirror"], ["дублирован", "mirror"],
    ["мультимонитор", "monitor"], ["мониторы", "monitor"], ["шкал", "scale"],
    ["увеличен", "scale"], ["дпи", "scale"], ["dpi", "scale"],
    ["ярлы", "shortcut"], ["горяч", "shortcut"], ["бинд", "shortcut"], ["кейбинд", "shortcut"],
    ["кнопк", "button"], ["клавиш", "keyboard"], ["расклад", "layout"],
    ["раскладклавиатур", "layout"], ["переключенииязыка", "language"],
    ["повторклавиш", "repeat"], ["кейборд", "keyboard"], ["keybind", "shortcut"],
    ["hotkey", "shortcut"], ["keybinding", "shortcut"],
    ["курсор", "cursor"], ["указател", "cursor"], ["поискуказателя", "pointer"],
    ["тачскрин", "touchscreen"], ["сенсорныйэкран", "touchscreen"], ["трекпад", "touchpad"],
    ["touchpad", "touchpad"], ["trackpad", "touchpad"], ["устройствоввода", "input"],
    ["чувствительност", "sensitivity"], ["ускорени", "acceleration"],
    ["естественн", "natural"], ["тап", "tap"], ["жест", "gesture"],
    ["свайп", "gesture"], ["перетаскиван", "drag"], ["прокрутк", "scroll"],
    ["тач", "touch"], ["скролл", "scroll"], ["колесик", "scroll"],
    ["оформлен", "appearance"], ["внешнийвид", "appearance"], ["дизайн", "appearance"],
    ["персонализац", "customisation"], ["кастомизац", "customisation"],
    ["customization", "customisation"], ["appearance", "customisation"],
    ["тема", "theme"], ["светл", "light"], ["темн", "dark"], ["ночн", "night"],
    ["акцентн", "accent"], ["палитр", "palette"], ["цветов", "colour"],
    ["color", "colour"], ["цвет", "colour"], ["обои", "wallpaper"],
    ["фон", "background"], ["картинка", "wallpaper"], ["изображен", "image"],
    ["живыеобои", "wallpaper"], ["скруглен", "rounding"], ["закруглен", "rounding"],
    ["прозрачн", "opacity"], ["непрозрачн", "opacity"], ["альфаканал", "opacity"],
    ["transparency", "opacity"], ["нечетк", "blur"], ["размыти", "blur"],
    ["анимац", "animation"], ["движени", "motion"], ["эффект", "effect"],
    ["шрифт", "font"], ["гарнитурашрифта", "font"], ["типограф", "font"],
    ["иконк", "icon"], ["пиктограмм", "icon"], ["значок", "icon"],
    ["логотип", "logo"], ["плашк", "panel"], ["таскбар", "taskbar"],
    ["задач", "taskbar"], ["статусбар", "bar"], ["статуспанел", "bar"],
    ["системныйлоток", "tray"], ["лоток", "tray"], ["док", "dock"],
    ["виджет", "widget"], ["лаунчер", "launcher"], ["лончер", "launcher"],
    ["пуск", "launcher"], ["боковаяпанель", "sidebar"], ["сайдбар", "sidebar"],
    ["меню", "menu"], ["всплывающ", "popup"], ["попап", "popup"],
    ["подсказк", "tooltip"], ["оповещен", "notification"], ["уведомлен", "notification"],
    ["нотификац", "notification"], ["донеспокоить", "disturb"], ["беззвучн", "mute"],
    ["тихийрежим", "disturb"], ["dnd", "disturb"],
    ["громкост", "volume"], ["динамик", "audio"], ["колонк", "audio"],
    ["наушник", "audio"], ["гарнитур", "audio"], ["гарнитура", "audio"],
    ["аудио", "audio"], ["звук", "audio"], ["микрофон", "microphone"],
    ["микроф", "microphone"], ["микшер", "volume"], ["мьют", "mute"],
    ["приглуш", "mute"], ["эквалайзер", "equalizer"], ["equaliser", "equalizer"],
    ["плеер", "player"], ["проигрывател", "player"], ["музык", "media"],
    ["медиа", "media"], ["трек", "track"], ["песн", "lyrics"], ["текстпесни", "lyrics"],
    ["сеть", "network"], ["сетев", "network"], ["интернет", "network"],
    ["соединен", "connection"], ["подключен", "connection"], ["проводн", "ethernet"],
    ["эзернет", "ethernet"], ["ethernet", "ethernet"], ["беспроводн", "wifi"],
    ["вайфай", "wifi"], ["вифи", "wifi"], ["роутер", "network"], ["маршрутизатор", "network"],
    ["впн", "vpn"], ["прокс", "proxy"], ["блютуз", "bluetooth"],
    ["блутуз", "bluetooth"], ["сопряжен", "pair"], ["спариван", "pair"],
    ["батаре", "battery"], ["аккумулятор", "battery"], ["заряд", "battery"],
    ["энерги", "power"], ["электропитан", "power"], ["питан", "power"],
    ["потреблен", "power"], ["электричеств", "power"], ["спящ", "suspend"],
    ["засыпан", "suspend"], ["сон", "suspend"], ["гибернац", "hibernate"],
    ["бодрствован", "awake"], ["несыпать", "awake"], ["блокиров", "lock"],
    ["локскрин", "power lock"], ["лок", "lock"], ["скринсейвер", "power lock"],
    ["screensaver", "power lock"], ["lockscreen", "power lock"], ["заставк", "power lock"],
    ["парол", "password"], ["секрет", "secret"], ["безопасност", "security"],
    ["приватност", "privacy"], ["конфиденциальност", "privacy"],
    ["отпечат", "fingerprint"], ["биометр", "fingerprint"],
    ["автозапуск", "autostart"], ["автозагруз", "autostart"], ["startup", "autostart"],
    ["сесси", "session"], ["сеанс", "session"], ["выключен", "shutdown"],
    ["завершениработы", "shutdown"], ["перезагруз", "restart"],
    ["аккаунт", "account"], ["учетн", "account"], ["пользовател", "user"],
    ["локал", "locale"], ["регион", "region"], ["язык", "language"],
    ["перевод", "language"], ["часовойпояс", "timezone"], ["таймзон", "timezone"],
    ["календар", "calendar"], ["дат", "date"], ["час", "clock"],
    ["файл", "file"], ["папк", "folder"], ["каталог", "directory"],
    ["хранилищ", "storage"], ["накопител", "storage"], ["диск", "disk"],
    ["разделдиска", "partition"], ["разделыдиска", "partition"], ["флешк", "usb"],
    ["монтирован", "mount"], ["шифрован", "encrypted"], ["шифр", "encrypted"],
    ["корзин", "trash"], ["поискфайлов", "file search"],
    ["буферобмена", "clipboard"], ["буфер", "clipboard"], ["копирован", "clipboard"],
    ["вставк", "paste"], ["истори", "history"], ["снимоксистемы", "checkpoint"],
    ["резервн", "backup"], ["восстановлен", "restore"], ["откат", "rollback"],
    ["диагностик", "diagnostics"], ["журнал", "logs"], ["лог", "logs"],
    ["служб", "service"], ["сервис", "service"], ["демон", "service"],
    ["процессор", "cpu"], ["цп", "cpu"], ["видеокарт", "gpu"], ["гпу", "gpu"],
    ["оператив", "memory"], ["памят", "memory"], ["озу", "memory"], ["ram", "memory"],
    ["производительност", "performance"], ["быстродейств", "performance"],
    ["приложен", "app"], ["программ", "app"], ["приложуха", "app"],
    ["расширен", "plugin"], ["плагин", "plugin"], ["дополнени", "plugin"],
    ["расширение", "plugin"], ["extension", "plugin"], ["аддон", "plugin"],
    ["правил", "rules"], ["окон", "window"], ["окн", "window"],
    ["тайлинг", "tiling"], ["плиточн", "tiling"], ["стекинг", "stacking"],
    ["плавающ", "floating"], ["фуллскрин", "fullscreen"], ["полноэкран", "fullscreen"],
    ["рабочийстол", "workspace"], ["воркспейс", "workspace"],
    ["виртуальныйстол", "workspace"], ["workspace", "workspace"],
    ["обновлен", "update"], ["прошивк", "firmware"], ["драйвер", "driver"],
    ["принтер", "printer"], ["печать", "printer"], ["сканер", "scanner"],
    ["доступност", "accessibility"], ["спецвозможност", "accessibility"],
    ["увеличительноестекло", "magnifier"], ["лупа", "magnifier"],
    ["контраст", "contrast"], ["озвучиван", "screen reader"],
    ["геолокац", "location"], ["локац", "location"], ["погода", "weather"],
    ["температур", "temperature"], ["градус", "temperature"],
    ["скринсейвер", "lock"], ["заставк", "lock"], ["блокиров", "lock"],
    ["автозапуск", "autostart"], ["автозагруз", "autostart"],
    ["прозрач", "opacity"], ["непрозрач", "opacity"],
    ["тачпад", "touchpad"], ["сенсорн", "touchpad"], ["мыш", "mouse"],
    ["энергосбереж", "power"], ["питан", "power"], ["батаре", "battery"],
    ["наушник", "audio"], ["динамик", "audio"], ["гарнитур", "audio"],
    ["вайфай", "wifi"],
    ["разрешени", "resolution"], ["герц", "refresh"], ["частота", "refresh"],
    ["тен", "shadow"], ["отступ", "gap"], ["гэп", "gap"], ["геп", "gap"],
    ["рамк", "border"], ["скругл", "rounding"], ["радиус", "radius"], ["угл", "corner"],
    ["масш", "scale"], ["монитор", "screen"], ["экран", "screen"],
    ["ворксп", "workspace"], ["рабоч", "workspace"], ["стол", "workspace"],
    ["секунд", "seconds"], ["дат", "date"], ["час", "clock"], ["врем", "clock"],
    ["тем", "theme"], ["обо", "wallpaper"], ["размыт", "blur"],
    ["прокрут", "scroll"], ["автоскрол", "autoscroll"], ["колес", "middle"],
    ["окн", "window"], ["окон", "window"], ["неактив", "border"],
    ["панел", "panel"], ["трей", "tray"], ["знач", "icon"], ["икон", "icon"],
    ["уведом", "notification"], ["звук", "audio"], ["громк", "volume"],
    ["микроф", "input"], ["язык", "language"], ["сеть", "network"], ["сетев", "network"],
    ["скорос", "refresh"], ["частот", "refresh"], ["размер", "size"], ["интенс", "intensity"],
    ["толщ", "width"], ["цвет", "colour"], ["блют", "bluetooth"], ["интерф", "interface"],
    ["клав", "keyboard"], ["сочет", "shortcut"], ["хотке", "shortcut"], ["погод", "weather"], ["акцент", "colour"],
    ["город", "city"], ["провайдер", "provider"], ["местополож", "location"],
    ["внутрен", "inner"], ["внешн", "outer"], ["прилож", "app"], ["ярк", "brightness"]
];

function normalise(value) {
    return String(value ?? "").normalize("NFKC").toLowerCase().replace(/ё/g, "е")
        .replace(/wi[\s-]*fi/g, "wifi").replace(/вай[\s-]*фай/g, "вайфай")
        .replace(/[\s.,;:/_&()\[\]{}+-]+/g, " ").trim();
}

// One insertion, deletion, replacement or adjacent transposition.
// Only compare full words, never fuzzy-match a short acronym or number.
function nearWord(a, b) {
    if (a.length < 4 || a.length > 48 || Math.abs(a.length - b.length) > 1 || /[0-9]/.test(a)) return false;
    if (a.length > b.length) return nearWord(b, a);
    let i = 0;
    while (i < a.length && a[i] === b[i]) ++i;
    if (a.length !== b.length) return a.slice(i) === b.slice(i + 1);
    return a.slice(i + 1) === b.slice(i + 1) ||
        (a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2));
}

// Build once per active UI language. Never instantiate a settings page for search.
function createIndex(translate) {
    return catalogue.map(entry => {
        const label = translate(entry.label, entry.context);
        const path = entry.path.map(p => translate(p, "")).join(" › ");
        const original = normalise(entry.label), local = normalise(label);
        const heading = original + " " + local;
        const scope = normalise(path + " " + entry.path.join(" "));
        const keywords = entry.keywords ?? "";
        const haystack = normalise(heading + " " + scope + " " + keywords + " " + translate(keywords, ""));
        return {entry, label, path, original, local, heading, haystack, words:(heading + " " + scope).split(" ")};
    });
}

function otherLayout(query) {
    const latin = "qwertyuiop[]asdfghjkl;'zxcvbnm,./";
    const cyrillic = "йцукенгшщзхъфывапролджэячсмитьбю.";
    const reverse = /[а-яё]/i.test(query);
    const from = reverse ? cyrillic : latin, to = reverse ? latin : cyrillic;
    return Array.from(query.toLowerCase(), c => from.includes(c) ? to[from.indexOf(c)] : c).join("");
}

function find(query, translate, index) {
    const raw = normalise(query);
    if (!raw) return [];
    const rows = index ?? createIndex(translate);
    const hits = ranked(raw, rows);
    if (raw.length >= 3 && (!hits.length || hits[0].score === 4)) {
        const alternate = normalise(otherLayout(query));
        if (alternate && alternate !== raw) {
            const corrected = ranked(alternate, rows);
            if (corrected.length && (!hits.length || corrected[0].score < hits[0].score)) return corrected;
        }
    }
    return hits;
}

function ranked(raw, rows) {
    var tokens = raw.split(/\s+/).map(token => {
        // A more specific stem wins: "скринсейвер" must not match "скрин".
        var alias = aliases.reduce((best, candidate) => token.startsWith(candidate[0]) && (!best || candidate[0].length > best[0].length) ? candidate : best, null);
        return alias ? [token, alias[1]] : [token];
    });
    var result = [];
    function matches(text, alternatives) {
        // Literal queries retain substring search. Expanded terms must start a
        // word, so the synonym "lock" does not also match "clock".
        return alternatives.some((term, index) => {
            if (index === 0) return text.includes(term);
            var position = text.indexOf(term);
            while (position > 0 && text[position - 1] !== " ") position = text.indexOf(term, position + 1);
            return position >= 0;
        });
    }
    for (const {entry, label, path, original, local, heading, haystack, words} of rows) {
        const missed = tokens.filter(a => !matches(haystack, a));
        if (missed.length > 1) continue;
        if (missed.length && !words.some(word => nearWord(missed[0][0], word))) continue;
        var score = missed.length ? 4 : (original === raw || local === raw) ? 0 : (original.startsWith(raw) || local.startsWith(raw)) ? 1
            : tokens.every(a => matches(heading, a)) ? 2 : 3;
        result.push(Object.assign({}, entry, {label:label, description:path, score:score}));
    }
    result.sort((a, b) => a.score - b.score || a.page - b.page);
    const seen = new Set();
    return result.filter(hit => {
        const key = JSON.stringify([hit.page, hit.subpages, hit.target || hit.match || hit.label]);
        if (seen.has(key)) return false;
        seen.add(key);
        return true;
    }).slice(0, 60);
}

catalogue.push({"page": 32, "subpages": [], "path": ["Desktop profiles"], "label": "Desktop profiles", "context": "", "target": "", "match": "", "keywords": "profiles appearance import export preview оформление профиль импорт экспорт"});

catalogue.push({"page": 33, "subpages": [], "path": ["Configuration history"], "label": "Configuration history", "context": "", "target": "", "match": "", "keywords": "history checkpoint restore rollback снимок история восстановление откат"});

catalogue.push({"page": 34, "subpages": [], "path": ["Application rules"], "label": "Application rules", "context": "", "target": "", "match": "", "keywords": "window rules opacity placement приложения правила окна прозрачность"});

catalogue.push({"page": 35, "subpages": [], "path": ["Individual input devices"], "label": "Individual input devices", "context": "", "target": "", "match": "", "keywords": "mouse touchpad keyboard devices мышь тачпад клавиатура устройства"});

catalogue.push({"page": 36, "subpages": [], "path": ["Settings workbench"], "label": "Settings workbench", "context": "", "target": "", "match": "", "keywords": "reset defaults schema overrides настройки сброс умолчанию"});

catalogue.push({"page": 37, "subpages": [], "path": ["Desktop health"], "label": "Desktop health", "context": "", "target": "", "match": "", "keywords": "diagnostics logs report service диагностика журналы службы отчёт"});

catalogue.push({"page": 38, "subpages": [], "path": ["First steps"], "label": "First steps", "context": "", "target": "", "match": "", "keywords": "welcome onboarding tour locale guide первое знакомство тур локаль"});

// Targets are stable even when the UI language changes.
catalogue.push(
    {page:52, subpages:[], path:["Self-healing"], label:"Self-healing", context:"", target:"", match:"", keywords:"самовосстановление журнал исправлений откат история сбоев оболочки repair history undo crash log"},
    {page:52, subpages:[], path:["Self-healing"], label:"Automatic repairs", context:"", target:"automaticRepairs", match:"", keywords:"самовосстановление автоматические исправления автоисправления automatic fixes"},
    {page:0, subpages:[], path:["Customisation"], label:"Desktop widget layout", context:"", target:"desktopWidgets", match:"", keywords:"виджеты рабочего стола часы дата ресурсы cpu ram desktop widgets"},
    {page:6, subpages:[], path:["Keyboard"], label:"Show shortcut hints", context:"", target:"shortcutHints", match:"", keywords:"нажатые сочетания клавиш Super F2 показ клавиш keycast"},
    {page:8, subpages:[], path:["Dock"], label:"Automatically hide the dock", context:"", target:"dockAutoHide", match:"", keywords:"автоскрытие дока скрывать док auto hide"},
    {page:8, subpages:[], path:["Dock"], label:"Cycle through windows", context:"", target:"dockCycleWindows", match:"", keywords:"окна приложения по кругу переключать группы щелчок док dock switch group"},
    {page:8, subpages:[], path:["Dock"], label:"Middle button", context:"", target:"dockMiddleClick", match:"", keywords:"СКМ средняя кнопка колёсико мыши закрыть открыть новое окно панель задач док middle click mouse wheel taskbar"},
    {page:1, subpages:[], path:["Display"], label:"Display profiles", context:"", target:"displayProfileName", match:"", keywords:"профили мониторов профили экранов сохранить расположение мониторов save monitor layout"},
    {page:1, subpages:[], path:["Display"], label:"Display protection", context:"", target:"displayTimeout", match:"", keywords:"подтверждение изменений экрана таймер отката confirmation timeout"},
    {page:6, subpages:[], path:["Keyboard"], label:"Keyboard layouts", context:"", target:"keyboardLayouts", match:"", keywords:"раскладки клавиатуры язык ввода keyboard layouts input language"},
    {page:1, subpages:[], path:["Display"], label:"Night light", context:"", target:"nightLight", match:"", keywords:"hyprsunset температура экрана ночной свет расписание"},
    {page:5, subpages:[], path:["Audio"], label:"Interface sounds", context:"", target:"interfaceSounds", match:"", keywords:"звуки интерфейса события схемы темы импорт звук оповещений KDE GNOME Dew FreeDesktop quiet hours тихие часы USB"},
    {page:11, subpages:[], path:["Power & lock"], label:"Battery warnings", context:"", target:"batteryWarnings", match:"", keywords:"заряд батареи аккумулятор предупреждения порог threshold"},
    {page:4, subpages:[], path:["Bluetooth"], label:"Prefer high quality codecs", context:"", target:"bluetoothCodecs", match:"", keywords:"кодеки WirePlumber LDAC aptX mSBC SBC"},
    {page:7, subpages:[2], path:["Panels","Taskbar"], label:"Show the bar on empty desktops", context:"", target:"taskbarBehaviour", match:"", keywords:"умное скрытие панели smart hide"},
    {page:7, subpages:[2], path:["Panels","Taskbar"], label:"Reveal edge (pixels)", context:"", target:"taskbarBehaviour", match:"", keywords:"ширина край края панели зона вызова"}
);
catalogue.push({page:5,subpages:[],path:["Audio"],label:"Equalizer",context:"",target:"playbackEqualizer",match:"",keywords:"эквалайзер звук бас частоты пресеты bass treble playback sound profile"});

var audioComfort = [
    {key:"safeAudioSwitch", ctl:"sw", label:"Limit starting volume after an output switch",
     desc:"Applies once when a different output becomes active; you can increase the volume afterwards."},
    {key:"switchVolumePercent", ctl:"step", label:"Starting volume limit (%)", lo:5, hi:100, step:5,
     when: source => source.safeAudioSwitch},
    {key:"quietDuringCalls", ctl:"sw", label:"Silence notifications while the microphone is in use",
     desc:"Applies to every recording stream, including voice notes. Your usual quiet-mode setting is preserved."}
];
var audioVolume = [
    {key:"audioIncrement", ctl:"step", label:"Volume step", desc:"Amount the volume changes per scroll (%)",
     pct:true, lo:1, hi:50, step:1},
    {key:"maxVolume", ctl:"step", label:"Max volume", desc:"Upper limit for output volume (%)",
     pct:true, lo:50, hi:200, step:5, adv:true}
];
for (const row of audioComfort.concat(audioVolume)) {
    const existing = catalogue.find(item => item.page === 5 && item.label === row.label);
    if (existing) {
        existing.target = row.key;
        if (row.key === "maxVolume") existing.keywords += " Allow volume above 100% усиление звука громкость выше 100";
    }
    else catalogue.push({page:5, subpages:[], path:["Audio"], label:row.label, context:"",
                         target:row.key, match:"", keywords:row.desc ?? ""});
}
catalogue.push({page:36,subpages:[],path:["Settings workbench"],label:"Import Hyprland settings",context:"",target:"hyprImport",match:"",keywords:"импорт конфигурации Hyprland отмена .conf"});
catalogue.push({page:16,subpages:[],path:["About"],label:"Machine dossier",context:"",target:"machineDossier",match:"",keywords:"досье штрихкод процессор память GPU экспорт"});
for (const label of ["Circle to Search","Copy text from screen","Copy QR code from screen"])
    catalogue.push({page:19,subpages:[],path:["Screen capture & sharing"],label,context:"",target:"screenRecognition",match:"",keywords:"OCR QR Lens распознать текст поиск по экрану"});
catalogue.push({page:19,subpages:[],path:["Screen capture & sharing"],label:"Screen sharing privacy",context:"",target:"castPrivacy",match:"",keywords:"скрыть приложение трансляция запись демонстрация окон"});
catalogue.push({page:44,subpages:[],path:["Performance & games"],label:"Game bar",context:"",target:"gameBarOptions",match:"",keywords:"игровая панель оверлей привязка карточек"});
