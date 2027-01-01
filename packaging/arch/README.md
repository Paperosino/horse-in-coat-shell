# Arch package

`build-package.sh` stages the repository tree, resolves runtime and build dependencies
via pacman and runs `makepkg`. The produced package bundles its own pinned
quickshell (v0.3.2) and a private Qt runtime under `/usr/share/hics/qs`,
so system quickshell/Qt updates cannot break the shell.

```bash
packaging/arch/build-package.sh            # build only
packaging/arch/build-package.sh --install  # build and install via pacman -U
```

Use stock `hyprland=0.57.2`. The package() step adds the GitHub-hosted
`hics-hyprland` dependency pin so the shell and pin can be installed together.
When updating, publish the dependency-only package and original Arch archive
under a new release tag, then update both digests in `hyprland-pin.sh`. For legacy installations see the
[migration procedure](../../INSTALL.en.md#arch). The package pins the graphics
library used by the compositor build. The native loader also checks the ABI.

### Checking a candidate

Build against the candidate headers with the matching Hyprland on PATH.
Set `HICS_TEST_NATIVE_DIR` to the staged `usr/share/hics/native`. In a Wayland
session run the following against the same candidate.

```sh
python3 tests/integration_native_abi.py
python3 tests/integration_xdg_size_hints_057.py
python3 tests/integration_closed_export.py
HICS_TEST_CAPTURE_PLUGIN="$HICS_TEST_NATIVE_DIR/hics-capture.so" python3 tests/integration_offscreen_capture.py
HICS_TEST_ROLES=1 HICS_TEST_CANVAS_WORKAREA=1 HICS_TEST_MEDIA_VIEWER=1 python3 tests/integration_stacking_workarea.py
python3 tests/integration_stacking_focus_motion.py
lua tests/window_relations.lua
node tests/fullscreen.js
```

Review both private adapters before raising the version pin. The window manager
reads xdg_toplevel limits without surface margins. Capture creates a failed
frame for a vanished target. Drop the corresponding hook once the upstream
implementation passes the same probe without it. A matching hash alone does
not verify these behaviours.

Notes:

- The built package is copied to the repository root; `KEEP_STAGING=1` keeps
  the temporary build directory for inspection.
- `sudo` prompts for a password normally; installation failures are reported
  as failures, while the built artifact remains available.
- The patched runtime is built against the exact Qt patch version pinned by
  the project. Updating system Qt may require a corresponding runtime port;
  the build rejects mismatched versions.

After installation and upgrades, the package reloads running systemd user
managers and activates/restarts `hic-session`, `hics-desktop`, `hics-displays`
and `hics-configuration` services in live Hyprland sessions automatically.
Inactive shells in TTY/expired sessions stay inactive; a live Hyprland session
starts all four hics user services on first installation. Hyprland and applications remain running.
If a user manager cannot be reached, the installer prints a warning and
continues with other users; run `hics-session restart` in that session.

Secrets use `libsecret` and the user's existing Secret Service. `gnome-keyring`
is a required runtime dependency, providing a default service on fresh installs.
The package does not replace an active provider, migrate collections, reset a
master password, or modify the distribution's PAM configuration. Automatic
unlocking depends on the login manager's PAM stack and matching login/keyring
passwords; passwordless/autologin sessions may require a separate unlock prompt.


From the repository root, `./install.sh` builds and installs everything required.
`./install.sh --package FILE` installs a prebuilt package and runtime dependencies.
`./install.sh --dry-run` prints the plan without installing or building.
Optional integrations from `optdepends` are not installed indiscriminately.
Persistent unit enabling also works offline; daemon activation requires a running
system manager. `hics-session start` imports the compositor environment and starts
its helper services idempotently. The screen reader is controlled by accessibility
settings.
