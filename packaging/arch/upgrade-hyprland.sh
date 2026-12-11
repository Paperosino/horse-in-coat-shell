#!/usr/bin/env bash
# Move the installed Hyprland stack to the version hic-shell is pinned to.
#
# The libraries aquamarine, hyprgraphics, hyprutils and hyprcursor change their
# sonames, so every package built against the old ones must move in the same
# pacman transaction: hyprland, hyprlock and hyprland-guiutils are rebuilt in
# the repositories for exactly this. Installing only the libraries fails with
# unsatisfiable soname dependencies.
#
# Usage: packaging/arch/upgrade-hyprland.sh [--dry-run]
# Run as your regular user; sudo asks for the password once.
set -euo pipefail

dry_run=0
package_arg=""
for arg in "$@"; do
    case "$arg" in
        --dry-run) dry_run=1 ;;
        -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
    esac
done

command -v pacman >/dev/null || { printf 'This requires Arch Linux and pacman.\n' >&2; exit 1; }
((EUID != 0)) || { printf 'Run this as your regular user, not root.\n' >&2; exit 1; }

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# Use HICS_HYPRLAND_PACKAGE, else the newest built copy next to the recipe.
custom_pkg=${HICS_HYPRLAND_PACKAGE:-$(ls -1 "$here"/hics-hyprland/hics-hyprland-0.57.2-*.pkg.tar.zst 2>/dev/null | sort -V | tail -1)}
if [[ -z $custom_pkg || ! -f $custom_pkg ]]; then
    printf 'Build the compositor package first:\n  (cd %s/hics-hyprland && makepkg -f)\n' "$here" >&2
    printf 'Then rerun this script, or pass the file as HICS_HYPRLAND_PACKAGE=/path/to/pkg.tar.zst.\n' >&2
    exit 1
fi

# One transaction: the repository upgrades the dependants, the local file
# replaces the official compositor. pacman resolves the whole set together.
# -dd skips the per-package dependency check: -U installs the local file
# without seeing the repository's versions of its own dependencies, which are
# pulled by the same transaction and are exactly the ones we require.
# hic-shell is rebuilt from this repository right after the move and pins the
# old compositor, so it is removed first. gimp is rebuilt for the libjxl that
# aquamarine pulls in; leaving it out makes pacman refuse the transaction.
stale_shell=()
pacman -Q hic-shell >/dev/null 2>&1 && stale_shell=(hic-shell)
mapfile -t targets < <(printf '%s\n' hyprland hyprland-guiutils hyprlock hyprtoolkit hyprlang hyprutils hyprgraphics hyprcursor aquamarine gimp | sort -u)

printf 'Packages to move:\n'
pacman -Qu "${targets[@]}" 2>/dev/null || true
if ((${#stale_shell[@]})); then printf 'hic-shell %s will be removed; ./install.sh installs the new build.\n' "$(pacman -Q hic-shell | awk '{print $2}')"; fi
printf '\nLocal compositor package: %s\n\n' "$custom_pkg"

if ((dry_run)); then
    ((${#stale_shell[@]})) && printf 'Would run:\n  sudo pacman -R --noconfirm %s\n' "${stale_shell[*]}"
    printf '  sudo pacman -S --needed --noconfirm %s\n  sudo pacman -U --noconfirm --ask=4 %s\n' "${targets[*]}" "$custom_pkg"
    exit 0
fi

# 1. Drop the shell that pins the old compositor. Its files stay on disk until
#    the new package is installed, so the session is not affected.
((${#stale_shell[@]})) && sudo -- pacman -R --noconfirm -- "${stale_shell[@]}"

# 2. Repository half: every dependant moves to the new sonames together.
sudo -- pacman -S --needed --noconfirm -- "${targets[@]}"

# 3. Swap the compositor itself; pacman's conflict handling replaces the
#    official package in place.
sudo -- pacman -U --noconfirm "$custom_pkg"

pacman -Q hyprland hics-hyprland 2>/dev/null || true
printf '\nNow log out and log back in so the session runs Hyprland 0.57.2,\nthen run ./install.sh to build and install hic-shell.\n'