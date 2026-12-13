# Arch package

`build-package.sh` stages the repository tree, resolves runtime and build dependencies
via pacman and runs `makepkg`. The produced package bundles its own pinned
quickshell (v0.3.2) and a private Qt runtime under `/usr/share/hics/qs`,
so system quickshell/Qt updates cannot break the shell.

```bash
packaging/arch/build-package.sh            # build only
packaging/arch/build-package.sh --install  # build and install via pacman -U
```

The installer requires the repository's `hics-hyprland` 0.57.2 package. With
`--install` it builds and installs that package first when needed; pacman handles
the conflict with official Hyprland. Log out and back in to run the new binary.
Build-only mode leaves the compositor package for manual installation and asks
you to rerun the build against its installed headers. For a prebuilt shell,
install `hics-hyprland` separately if it is unavailable in your pacman repositories.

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
