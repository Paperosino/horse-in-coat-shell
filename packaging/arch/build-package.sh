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
source "$here/hyprland-pin.sh"
check_shell_dependencies() {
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
        # GitHub supplies the version pin outside the pacman repositories.
        for index in "${!missing[@]}"; do
            if [[ ${missing[index]} == hyprland=* ]]; then unset 'missing[index]'; fi
        done
        # Respect an installed provider. For new installations avoid pulling
        # a GPU stack just to segment a wallpaper.
        local i
        for i in "${!missing[@]}"; do
            if [[ ${missing[i]} == python-onnxruntime ]]; then
                missing[i]=python-onnxruntime-cpu
            fi
        done
    fi
}
source "$here/review.sh"
show_install_plan() {
    local plan=""
    printf 'Plan: GitHub hics-hyprland pin, standard hyprland 0.57.2, matching headers and shell dependencies. No changes made.\n'
    check_shell_dependencies
    if ((${#missing[@]})); then
        plan=$(pacman -Sp --needed --print-format '%n %s %l' -- "${missing[@]}")
    fi
    review_archives "$plan" 0
}
while true; do
    show_install_plan
    if ((dry_run)); then exit 0; fi
    if ((!install_requested)) || review_confirm; then break; fi
done
pin_status=$(pin_state)
if [[ $pin_status == legacy ]]; then
    printf 'Migrate with a matching prebuilt shell: %s/upgrade-hyprland.sh FILE.pkg.tar.zst\n' "$here" >&2
    exit 1
fi
if ((!install_requested)) && ! pacman -Q hyprland >/dev/null 2>&1; then
    echo 'Build against the standard hyprland 0.57.2 package first.' >&2
    exit 1
fi
if ! pacman -Q hyprland >/dev/null 2>&1; then
    fetch_stock
    sudo -- pacman -U -- "$stock_package"
fi
check_shell_dependencies
if ((${#missing[@]})); then
    printf 'Installing missing runtime/build dependencies: %s\n' "${missing[*]}"
    sudo -- pacman -S --needed -- "${missing[@]}"
fi
command -v rsync >/dev/null || { printf 'rsync is required for source staging.\n' >&2; exit 1; }
abi=$(python3 -c 'import json,subprocess; v=json.loads(subprocess.check_output(["Hyprland","--version-json"])); assert v.get("version") == "0.57.2" and v.get("abiHash"), "Unexpected Hyprland version or ABI"; print(v["abiHash"])')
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
rsync -a --exclude='/.git' --exclude='/.research' --exclude='/build' --exclude='/pkg' --exclude='/src' --exclude='/*.pkg.tar.*' \
    --exclude='/packaging/arch/hics-hyprland/' \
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
    if ((${#artifacts[@]} == 1)); then
        bash "$root/install.sh" --package "${artifacts[0]}"
    else
        sudo -- pacman -U -- "${artifacts[@]}"
    fi
    printf 'Package installed. Log out and back in so the session runs Hyprland 0.57.2; hics services are enabled by the installation hook.\n'
fi
