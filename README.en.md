<p align="center">
  <img src="shell/assets/logo.svg" width="86" alt="hics">
</p>
<h1 align="center">hics</h1>
<p align="center"><strong>A Hyprland desktop with four window layouts</strong></p>
<p align="center"><a href="INSTALL.en.md">Installation</a>　·　<a href="docs/media/README.md">Gallery</a>　·　<a href="#first-steps">Shortcuts</a>　·　<a href="MAINTENANCE.md#обновление">Updates</a>　·　<a href="README.md">Русский</a></p>

<a id="demo"></a>

<p align="center">
  <a href="docs/media/desktop/dashboard.gif"><img src="docs/media/desktop/dashboard.png" width="100%" alt="The hics dashboard with calendar, clock and system gauges"></a>
  <br>
  <a href="docs/media/desktop/dashboard.gif">▶ Watch the dashboard</a>　·　
  <a href="docs/media/desktop/modes.png">Window layout picker</a>　·　
  <a href="docs/media/README.md#stills">Still images</a>
</p>

Move and overlap windows in **stacking**, divide the screen in **tiling**, or browse columns in **scrolling**. **Canvas** gives you an infinite workspace with zoom, pan and a minimap.

Press **Super+F1** to see the current shortcuts or switch layouts. The shell remembers window placement. Choose Russian, English or the system language in Settings.

## Explore hics

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/control.gif"><img src="docs/media/desktop/control.png" width="100%" alt="Control center"></a>
      <br><strong><a href="docs/media/desktop/control.gif">▶ Control center</a></strong><br>Middle-click Power, then select the pencil to rearrange blocks and choose quick actions.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/launcher.gif"><img src="docs/media/desktop/launcher.png" width="100%" alt="Launcher"></a>
      <br><strong><a href="docs/media/desktop/launcher.gif">▶ Launcher</a></strong><br>Press Super+D to open the launcher. Compare the grid, tiles, detailed list and minimal view.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/sidebar.gif"><img src="docs/media/desktop/sidebar.png" width="100%" alt="Notifications"></a>
      <br><strong><a href="docs/media/desktop/sidebar.gif">▶ Notifications</a></strong><br>Select the bell and filter messages by app or text.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/editor.png"><img src="docs/media/desktop/editor.png" width="100%" alt="Layout editor"></a>
      <br><strong><a href="docs/media/desktop/editor.png">Layout editor</a></strong><br>Use the arrows to reorder blocks and the eye button to hide individual controls.
    </td>
  </tr>
</table>

[All four recordings and earlier demos](docs/media/README.md) · [Configuration and shortcuts (Russian)](CONFIGURATION.md)

Captured in a separate hics session with a sample profile, notifications and device states. Select a card marked ▶ to play a recording.

## Features

- **Four window modes.** Scrolling, stacking, tiling and canvas — an infinite
  canvas with zoom, panning, grid snapping and a minimap. One key binding
  cycles the modes; window placement and sizes are remembered.
- **Spatial overview.** Thumbnails of windows and workspaces. In stacking —
  Alt+Tab with window previews.
- **Taskbar.** App grouping, pinning and previews, workspaces, system tray.
  Element composition and placement are configurable.
- **Dock.** A panel with pinned and running apps plus the full app list;
  pin and unpin from the right-click menu.
- **Search & launch.** Applications, calculator, clipboard, theme and
  wallpaper picking.
- **Notifications.** History, grouping, actions and a do-not-disturb mode.
- **System management.** Sound, network, Bluetooth, screenshots and screen
  recording.
- **Dashboard.** Calendar, media player, system state and weather.
- **Appearance.** 18 built-in colour schemes, light and dark modes, accents,
  UI scale, gaps, rounding, transparency and animations.
- **Lock & auth.** A lock screen with PAM and a built-in Polkit agent.

## Settings through the shell

Advanced settings live right in the UI (**Settings**, opened from the panel
or the application launcher) — no configuration files to hand-edit:

- **Display.** Drag-and-drop monitor arrangement (with edge snapping),
  resolution, refresh rate (dependent on the chosen resolution), scale,
  orientation and VRR per output. Changes are saved to `monitors.lua` and
  survive restarts.
- **Keyboard.** Layouts from the full xkb catalogue with a variant per layout,
  a switching shortcut, Caps Lock behaviour, compose key, Num Lock on login,
  key repeat delay and rate. Saved to `keyboard.lua`.
- **Power & lock.** Timeouts for locking, screen off (DPMS) and suspend:
  presets, a custom value in minutes, or never.
- **Dock.** Enable, position (top/bottom) and icon size.
- **Appearance, panels, apps, language & region, keyboard shortcuts** —
  themes, accents, scale, transparency, panel composition, favourite and
  hidden apps, UI language, and a searchable list of active bindings.

## Installation

- [Arch Linux / CachyOS / EndeavourOS / Manjaro](INSTALL.en.md#arch) — the
  recommended way is the package build: `packaging/arch/build-package.sh --install`.
  The package bundles its own Quickshell and a private Qt runtime, so system
  updates of `quickshell` and `qt6-*` never affect the shell.
- [NixOS](INSTALL.en.md#nixos) — package with NixOS/Home Manager modules.

Requires **Hyprland 0.57.2**. After a Hyprland ABI change the native modules
must be rebuilt.

[Updates and recovery](MAINTENANCE.md#обновление).

## First steps

| Binding | Action |
| --- | --- |
| `Super+Ctrl+Shift+M` | Cycle window modes (scrolling → stacking → tiling → canvas) |
| `Super` | Open the dashboard |
| `Super+D` | Application launcher |
| `Super+O` | Overview of windows and workspaces |
| `Super+Return` | Terminal |
| `Super+H` / `Super+L` | Neighbouring window in scrolling |
| `Super+J` / `Super+K` | Neighbouring workspace |
| `Super+Alt+Space` | Toggle floating |
| `Alt+Tab` | Window switcher in stacking |
| `Super+Q` | Close window |
| `Ctrl+Super+L` | Lock the session |

The full, searchable list of bindings is in **Keyboard shortcuts** in the
settings.

In scrolling mode, swipe horizontally with three fingers to scroll columns and
vertically to switch workspaces. Swipe up with four fingers to open overview;
swipe down to activate the selection and close it.
[Gesture settings (Russian)](CONFIGURATION.md#жесты-тачпада).

## Documentation

- [Configuration, shortcuts, themes and weather (Russian)](CONFIGURATION.md)
- [Updates, diagnostics and manual removal (Russian)](MAINTENANCE.md)
- [Third-party components and licences](THIRD_PARTY.md)

## Credits and licence

The project is based on [hyprstack-shell](https://github.com/hase9awa/hyprstack-shell)
and [Caelestia shell](https://github.com/caelestia-dots/shell) — many thanks to
their authors for the thoughtful architecture, code and inspiration.
It also uses [Quickshell](https://quickshell.org/),
[Hyprland](https://hypr.land/), a modified hyprbars,
[Phantomat](https://github.com/kaolti/phantomat) (spatial overview)
and [M3Shapes](https://github.com/soramanew/m3shapes).

Licence: [GPL-3.0](LICENSE). Component and font licences are listed
in [THIRD_PARTY.md](THIRD_PARTY.md).
