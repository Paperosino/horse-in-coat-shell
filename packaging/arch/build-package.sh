#!/usr/bin/env bash
# Build/install from one dependency manifest; never run makepkg as root.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd -- "$here/../.." && pwd -P)
if ((EUID == 0)); then
    printf 'Run this script as your regular user, without sudo.\n' >&2
    exit 1
fi
command -v pacman >/dev/null || { printf 'This installer requires Arch Linux and pacman.\n' >&2; exit 1; }
install_requested=0
dry_run=0
args=()
for arg in "$@"; do
    case "$arg" in
        --dry-run) dry_run=1 ;;
        --install|-i) install_requested=1 ;;
        -si|-is) install_requested=1; args+=(-s) ;;
        --help|-h)
            printf 'Usage: %s [--install] [--dry-run] [makepkg options]\n' "$0"
            exit 0 ;;
        *) args+=("$arg") ;;
    esac
done
# Runtime libraries are also required to link the source build. Pacman resolves
# virtual providers/version constraints; PKGBUILD is the only dependency list.
mapfile -t dependencies < <(bash -c 'source "$1"; printf "%s\n" "${depends[@]}" "${makedepends[@]}"' _ "$here/PKGBUILD")
missing=()
if output=$(pacman -T "${dependencies[@]}"); then
    :
else
    status=$?
    if ((status != 127)); then
        printf 'pacman could not check dependencies (status %s).\n' "$status" >&2
        exit "$status"
    fi
    mapfile -t missing <<< "$output"
fi
if ((dry_run)); then
    printf 'Missing runtime/build dependencies: %s\n' "${missing[*]:-(none)}"
    printf 'Plan: install missing dependencies with pacman; validate Hyprland ABI; build as user; copy package to %s\n' "$root"
    if ((install_requested)); then printf 'Then install the package with pacman -U; package hooks enable hics services.\n'; fi
    exit 0
fi
if ((${#missing[@]})); then
    printf 'Installing missing runtime/build dependencies: %s\n' "${missing[*]}"
    # Prompt normally. Do not silently downgrade --install to build-only.
    sudo -- pacman -S --needed -- "${missing[@]}"
fi
command -v rsync >/dev/null || { printf 'rsync is required for source staging.\n' >&2; exit 1; }
# The pinned compositor ships as hics-hyprland. Build it here so the native
# plugins and the running compositor always share one ABI. Nothing is installed
# or restarted silently: the package is offered to pacman -U with the shell, and
# a session that is still on the old compositor is told to log out first.
hyprland_dir="$here/hics-hyprland"
compositor_pkgs=()
hypr_ok=$(python3 - <<'PYCHECK' || true
import json, subprocess
try:
    version = json.loads(subprocess.check_output(["Hyprland", "--version-json"]))
except Exception:
    print("missing"); raise SystemExit
print("ok" if version.get("version") == "0.57.2" and version.get("abiHash") else "other")
PYCHECK
)
if [[ $hypr_ok == ok ]]; then
    abi=$(python3 -c 'import json,subprocess; print(json.loads(subprocess.check_output(["Hyprland","--version-json"]))["abiHash"])')
else
    [[ -f $hyprland_dir/PKGBUILD ]] || { printf 'Hyprland 0.57.2 is required; %s/PKGBUILD is missing.\n' "$hyprland_dir" >&2; exit 1; }
    printf 'Current compositor: %s. Building the pinned compositor package.\n' "$hypr_ok"
    if ! (cd -- "$hyprland_dir" && makepkg -f --nocheck --nodeps); then
        printf 'The compositor package did not build; see %s.\n' "$hyprland_dir" >&2
        exit 1
    fi
    mapfile -t compositor_pkgs < <(cd -- "$hyprland_dir" && makepkg --packagelist)
    printf 'Built the pinned compositor: %s\n' "${compositor_pkgs[@]}"
    printf 'Install it with pacman -U %s, log out and back in, then rerun this script.\n' "${compositor_pkgs[*]}" >&2
    exit 1
fi
python3 "$root/distribution/check_headers.py" "$abi"
stage=$(mktemp -d "${TMPDIR:-/tmp}/hics-package.XXXXXXXX")
cleanup() {
    if [[ ${KEEP_STAGING:-0} == 1 ]]; then printf 'Staging directory kept: %s\n' "$stage";
    else rm -rf -- "$stage"; fi
}
trap cleanup EXIT
stage=$(cd -- "$stage" && pwd -P)
case "$stage/" in "$root/"*) printf 'TMPDIR must be outside the source repository.\n' >&2; exit 1 ;; esac
mkdir -p "$stage/src/hics"
rsync -a --exclude='/.git' --exclude='/build' --exclude='/pkg' --exclude='/src' --exclude='/*.pkg.tar.*' \
    "$root/" "$stage/src/hics/"
cp "$here/PKGBUILD" "$stage/PKGBUILD"
cp "$here/hic-shell.install" "$stage/hic-shell.install"
# Keep paths predictable even when the user's makepkg.conf defines PKGDEST or
# BUILDDIR. --packagelist is authoritative; never glob detached signatures.
cd "$stage"
export PKGDEST="$stage" BUILDDIR="$stage/build"
makepkg --cleanbuild "${args[@]}" "PKGDEST=$stage" "BUILDDIR=$stage/build"
mapfile -t packages < <(makepkg --packagelist "${args[@]}" "PKGDEST=$stage" "BUILDDIR=$stage/build")
artifacts=()
for pkg in "${packages[@]}"; do
    [[ -f $pkg && $pkg != *.sig ]] || { printf 'Missing built package: %s\n' "$pkg" >&2; exit 1; }
    dest="$root/$(basename -- "$pkg")"
    cp -f -- "$pkg" "$dest"
    if [[ -f $pkg.sig ]]; then cp -f -- "$pkg.sig" "$dest.sig"; fi
    artifacts+=("$dest")
done
((${#artifacts[@]})) || { printf 'makepkg produced no packages.\n' >&2; exit 1; }
printf 'Built package: %s\n' "${artifacts[@]}"
if ((install_requested)); then
    sudo -- pacman -U -- "${artifacts[@]}"
    printf 'Package installed. Log out and back in so the session runs Hyprland 0.57.2; hics services are enabled by the installation hook.\n'
fi
