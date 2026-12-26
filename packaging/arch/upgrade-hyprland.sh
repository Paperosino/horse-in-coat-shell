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
root=$(cd -- "$here/../.." && pwd -P)
# Use HICS_HYPRLAND_PACKAGE, else the newest built copy next to the recipe.
custom_pkg=${HICS_HYPRLAND_PACKAGE:-$(ls -1 "$here"/hics-hyprland/hics-hyprland-0.57.2-*.pkg.tar.zst 2>/dev/null | sort -V | tail -1)}
if [[ -z $custom_pkg || ! -f $custom_pkg ]]; then
    printf 'Build the compositor package first:\n  (cd %s/hics-hyprland && makepkg -f)\n' "$here" >&2
    printf 'Then rerun this script, or pass the file as HICS_HYPRLAND_PACKAGE=/path/to/pkg.tar.zst.\n' >&2
    exit 1
fi

# A package revision on the pinned ABI needs neither shell removal nor
# a distribution-wide library migration. Keep normal pacman dependency checks.
if [[ $(pacman -Q hics-hyprland 2>/dev/null || true) == "hics-hyprland 0.57.2-"* ]]; then
    [[ $(pacman -Qp -- "$custom_pkg") == "hics-hyprland 0.57.2-"* ]] || {
        printf 'Expected a local hics-hyprland 0.57.2 package.\n' >&2
        exit 1
    }
    printf 'Update the pinned compositor in place: sudo pacman -U --needed -- %q\n' "$custom_pkg"
    if ((!dry_run)); then
        sudo -- pacman -U --needed -- "$custom_pkg"
        printf 'Log out and back in to start the updated compositor.\n'
    fi
    exit 0
fi

# Migration from another compositor or ABI.
stale_shell=()
pacman -Q hic-shell >/dev/null 2>&1 && stale_shell=(hic-shell)

# The set is not hand-written. Every installed package that links a library
# whose soname changes must move in the same transaction, and that includes
# packages nobody thinks of in advance: an earlier version of this script
# listed the Hyprland packages only, so after the move ffmpeg and Telegram
# could no longer load libjxl. Ask pacman instead: -S with the versions we
# need reports exactly which packages would be broken, and those are the ones
# to upgrade together.
soname_deps=(
    'hyprutils>=0.14.5' 'hyprgraphics>=0.8.0' 'hyprcursor>=0.1.14'
    'aquamarine>=0.16.0' 'libjxl>=0.13.0'
)
targets=()
while IFS= read -r line; do
    package=${line##* }          # ":: installing ffmpeg (2:9.0-1.1) breaks ..."
    package=${package#\(}; package=${package%\)}
    [[ $package =~ ^[a-z0-9@._+-]+$ ]] && targets+=("$package")
done < <(pacman -S --print --needed "${soname_deps[@]}" 2>&1 | grep -oE "installing [^ ]+ \([^)]+\) breaks dependency '[^']+' required by [^ ]+" | awk '{print ":: " $NF}')

# Always include the compositor packages themselves: the soname check only
# names the packages that would be left broken, not the ones whose upgrade
# introduces the new libraries.
for package in hyprland hyprland-guiutils hyprlock hyprtoolkit hyprlang hyprutils hyprgraphics hyprcursor aquamarine libjxl; do
    targets+=("$package")
done
mapfile -t targets < <(printf '%s\n' "${targets[@]}" | sort -u)

printf 'Packages to move:\n'
pacman -Qu "${targets[@]}" 2>/dev/null || true
if ((${#stale_shell[@]})); then printf 'hic-shell %s will be removed; ./install.sh installs the new build.\n' "$(pacman -Q hic-shell | awk '{print $2}')"; fi
printf '\nLocal compositor package: %s\n\n' "$custom_pkg"

if ((dry_run)); then
    ((${#stale_shell[@]})) && printf 'Would run:\n  sudo pacman -R --noconfirm %s\n' "${stale_shell[*]}"
    printf '  sudo pacman -S --needed --noconfirm %s\n  sudo pacman -U --noconfirm --ask=4 %s\n' "${targets[*]}" "$custom_pkg"
    exit 0
fi

# 1. Drop the shell that pins the old compositor. pacman deletes its files, so
#    a running session loses the shell until ./install.sh restores it: do this
#    step when a logout is acceptable, not in the middle of work.
((${#stale_shell[@]})) && sudo -- pacman -R --noconfirm -- "${stale_shell[@]}"

# 2. Repository half: every dependant moves to the new sonames together.
sudo -- pacman -S --needed --noconfirm -- "${targets[@]}"

# 3. Swap the compositor itself; pacman's conflict handling replaces the
#    official package in place.
sudo -- pacman -U --noconfirm --ask=4 "$custom_pkg"

pacman -Q hyprland hics-hyprland 2>/dev/null || true

# 4. Put the shell back. Removing it in step 1 deleted its files, so a session
#    left without this step has no panel at all; ./install.sh does this too,
#    but the script must not end in a state the user did not ask for.
shell_pkg=${HICS_SHELL_PACKAGE:-$(ls -1 "$root"/hic-shell-*.pkg.tar.zst 2>/dev/null | sort -V | tail -1)}
if ((${#stale_shell[@]})); then
    if [[ -n $shell_pkg && -f $shell_pkg ]]; then
        printf 'Installing the shell back from %s\n' "$shell_pkg"
        sudo -- pacman -U --noconfirm "$shell_pkg"
    else
        printf '\nNo built shell package found. Run ./install.sh to rebuild and install it;\nuntil then the panel is missing from this session.\n' >&2
    fi
fi
printf '\nLog out and log back in so the session runs Hyprland 0.57.2.\n'