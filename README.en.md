<p align="center">
  <img src="docs/media/brand/cover.svg" width="100%" alt="hics · horse in a coat shell">
</p>
<h1 align="center">Four window layouts for Hyprland</h1>
<p align="center">
  <a href="INSTALL.en.md">Install</a> · <a href="docs/media/README.md">Gallery</a> · <a href="#keys">Shortcuts</a> · <a href="README.md">Русский</a>
</p>

**hics** is a desktop shell for Hyprland. Put your editor beside a browser, scroll through columns of windows or zoom out to find a project on the canvas. Press **Super+F1** to choose a layout and keep working with the same apps.

<a id="demo"></a>
<p align="center">
  <a href="docs/media/desktop/dashboard.gif"><img src="docs/media/desktop/dashboard.png" width="100%" alt="The hics dashboard with a calendar, clock and resource monitors"></a>
  <br>
  <a href="docs/media/desktop/dashboard.gif">▶ Watch the dashboard</a> · <a href="docs/media/README.md#stills">Still images</a>
</p>

## Arrange your windows

![Stacking · Tiling · Scrolling · Canvas](docs/media/brand/layouts.svg)

- **Stacking** — move windows freely. Drag one to an edge or corner and pick a neighbour from the previews. Pull it away to restore its previous size.
- **Tiling** — open apps side by side. New windows share the available space automatically.
- **Scrolling** — swipe through columns with three fingers or move between windows with **Super+H** and **Super+L**.
- **Canvas** — spread projects across an infinite canvas. Zoom in and out and use the minimap to navigate.

[First-run layout picker](docs/media/desktop/modes.png) · [Snapping and PiP (RU)](docs/WINDOW_DECORATIONS.md) · [Touchpad gestures (RU)](CONFIGURATION.md#жесты-тачпада)

## Desktop tour

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/launcher.gif"><img src="docs/media/desktop/launcher.png" width="100%" alt="Launcher"></a>
      <br><strong><a href="docs/media/desktop/launcher.gif">▶ Launcher</a></strong><br>
      Press Super+D to find apps and files, evaluate an expression or run a command.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/control.gif"><img src="docs/media/desktop/control.png" width="100%" alt="Control centre"></a>
      <br><strong><a href="docs/media/desktop/control.gif">▶ Control centre</a></strong><br>
      Switch devices, adjust brightness and record your screen. Middle-click the power icon to show system load.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/sidebar.gif"><img src="docs/media/desktop/sidebar.png" width="100%" alt="Notifications"></a>
      <br><strong><a href="docs/media/desktop/sidebar.gif">▶ Notifications</a></strong><br>
      Click the bell to search your history by app or message text.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/editor.png"><img src="docs/media/desktop/editor.png" width="100%" alt="Panel editor"></a>
      <br><strong><a href="docs/media/desktop/editor.png">Panel editor</a></strong><br>
      Click the pencil. Move blocks with the arrows and hide the ones you rarely use with the eye icon.
    </td>
  </tr>
</table>

[All recordings and archive](docs/media/README.md) · [Panel settings (RU)](CONFIGURATION.md#содержимое-панели-управления)

Screenshots and recordings show hics 1.1.1-198 in a separate session with sample data and a Russian interface. Select ▶ to play a recording.

<details>
<summary><strong>What else is in the shell?</strong></summary>

- **Workspaces.** Press Super+O to move windows between workspaces or reorder the workspaces themselves. The dock groups windows by app and shows previews.
- **Personalisation.** Pick a light or dark palette, change the panel layout and adjust scaling, corner radii, transparency and motion.
- **Devices.** Manage network connections, Bluetooth, audio, screenshots and screen recording from the desktop.
- **Session.** The lock screen uses PAM. A built-in Polkit agent handles authorisation prompts.

</details>

## Installation

**Arch Linux, CachyOS, EndeavourOS and Manjaro.** Run the installer as a regular user. Native modules require **Hyprland 0.57.2**. If the pinned build is missing, pacman may ask to replace your system Hyprland with `hics-hyprland`. [What the installer changes](INSTALL.en.md#arch)

```bash
git clone https://github.com/Paperosino/horse-in-coat-shell.git hics
cd hics
./install.sh
```

After installation, sign out and choose **HICS** on the login screen. The package bundles Quickshell and a private Qt runtime. Rebuild the native modules when the Hyprland ABI changes.

**NixOS** · [Install with NixOS and Home Manager modules](INSTALL.en.md#nixos)

**Already running hics?** [Updates](MAINTENANCE.md#обновление) · [Diagnostics](MAINTENANCE.md#диагностика) · [Recovery](MAINTENANCE.md#восстановление-прежнего-окружения) (RU)

<a id="keys"></a>

## First steps

These are the default shortcuts. Profiles and personal bindings can override them. Press **Super+F1** to see your active bindings.

| Binding | Action |
| --- | --- |
| `Super+Ctrl+Shift+M` | Cycle window modes |
| `Super+F1` | Window modes and shortcut help |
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

## Settings and documentation

The desktop supports English, Russian and the system language. The detailed guides below are in Russian.

| Task | Guide |
| --- | --- |
| Arrange displays, enable VRR and change keyboard layouts | [Displays and keyboard](CONFIGURATION.md#экраны-и-клавиатура) |
| Pick a palette, wallpaper and night light schedule | [Themes](CONFIGURATION.md#темы-и-обои) · [Night light](CONFIGURATION.md#яркость-и-ночной-свет) |
| Customise the dock, window previews and motion | [Dock menu](CONFIGURATION.md#управление-окнами-и-меню-дока) · [Animations](CONFIGURATION.md#анимации-дока-и-окон-стакинга) |
| Change the interface language or remap a shortcut | [Language](CONFIGURATION.md#язык-и-регион) · [Shortcuts](CONFIGURATION.md#горячие-клавиши) |
| Change sleep and lock timers | [Power and lock](CONFIGURATION.md#питание-и-блокировка) |
| Annotate a screenshot or extract text from it | [Pig Stump editor](https://github.com/Paperosino/pig-stump) |

[All settings](CONFIGURATION.md) · [Maintenance](MAINTENANCE.md) · [Third-party components](THIRD_PARTY.md)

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
