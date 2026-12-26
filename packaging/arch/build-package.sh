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
# Build the compositor first: the official hyprland package also satisfies the
# virtual hyprland dependency but does not contain our pinned patches.
hyprland_dir="$here/hics-hyprland"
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
compositor_ready() {
    pacman -Q hics-hyprland >/dev/null 2>&1 &&
        pacman -T 'hics-hyprland=0.57.2' 'hics-hyprland>=0.57.2-6' >/dev/null 2>&1
}
show_install_plan() {
    local plan="" assets=0 tools status
    local -a targets=() build_deps=()
    printf "Offline OCR includes Tesseract and English and Russian language data.\n"
    printf 'Plan: build/install hics-hyprland if needed; install missing dependencies; build the shell.\n'
    if ((install_requested)); then printf 'Install the shell with pacman. Log out if the compositor changes.\n'; fi
    printf 'No changes made.\n'
    check_shell_dependencies
    if ! compositor_ready; then
        mapfile -t build_deps < <(bash -c 'source "$1"; printf "%s\n" "${makedepends[@]}"' _ "$hyprland_dir/PKGBUILD")
        if tools=$(pacman -T "${build_deps[@]}"); then :
        else
            status=$?
            ((status == 127)) || exit "$status"
            mapfile -t targets <<< "$tools"
        fi
        # Size of the checksum-pinned upstream release in hics-hyprland/PKGBUILD.
        assets=55858187
        if [[ -f ${SRCDEST:-$hyprland_dir}/Hyprland-0.57.2.tar.gz ]]; then assets=0; fi
        printf 'Local compositor build: hics-hyprland 0.57.2-6\n'
    fi
    for dependency in "${missing[@]}"; do
        if [[ $dependency == hics-hyprland* || $dependency == hyprland ]]; then
            printf 'Local compositor build: %s\n' "$dependency"
        else
            targets+=("$dependency")
        fi
    done
    if ((${#targets[@]})); then
        plan=$(pacman -Sp --needed --print-format '%n %s %l' -- "${targets[@]}")
    fi
    review_archives "$plan" "$assets"
}
while true; do
    show_install_plan
    if ((dry_run)); then exit 0; fi
    if ((!install_requested)) || review_confirm; then break; fi
done
if ! compositor_ready; then
    [[ -f $hyprland_dir/PKGBUILD ]] || { printf 'Missing hics-hyprland PKGBUILD.\n' >&2; exit 1; }
    printf 'Building the pinned hics-hyprland compositor.\n'
    # Never `makepkg -s` here: the new libraries change sonames, so installing
    # only the missing ones is refused while hyprland/hyprlock/hyprtoolkit still
    # link the old versions. upgrade-hyprland.sh moves the whole set at once.
    # Build-time tools (hyprwayland-scanner, hyprland-protocols, glaze) are
    # installed explicitly, because building without dependency checks would
    # otherwise fail halfway through configure.
    mapfile -t build_deps < <(bash -c 'source "$1"; printf "%s\n" "${makedepends[@]}"' _ "$hyprland_dir/PKGBUILD")
    missing_deps=()
    if ! output=$(pacman -T "${build_deps[@]}"); then
        mapfile -t missing_deps <<< "$output"
    fi
    if ((${#missing_deps[@]})); then
        printf 'Installing compositor build dependencies: %s\n' "${missing_deps[*]}"
        sudo -- pacman -S --needed -- "${missing_deps[@]}"
    fi
    (cd -- "$hyprland_dir" && makepkg -f --nocheck --nodeps)
    mapfile -t compositor_pkgs < <(cd -- "$hyprland_dir" && makepkg --packagelist)
    ((${#compositor_pkgs[@]})) || { printf 'No compositor package was built.\n' >&2; exit 1; }
    for pkg in "${compositor_pkgs[@]}"; do
        [[ -f $pkg && $pkg != *.sig ]] || { printf 'Missing compositor package: %s\n' "$pkg" >&2; exit 1; }
    done
    if ((!install_requested)); then
        printf 'Built %s.\nSwitch the compositor with:\n  %s/upgrade-hyprland.sh\n' "${compositor_pkgs[*]}" "$here" >&2
        exit 1
    fi
    HICS_HYPRLAND_PACKAGE="${compositor_pkgs[0]}" "$here/upgrade-hyprland.sh" || {
        printf 'The compositor switch did not complete; see the output above.\n' >&2
        exit 1
    }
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
    --exclude='/packaging/arch/hics-hyprland/src' --exclude='/packaging/arch/hics-hyprland/pkg' \
    --exclude='/packaging/arch/hics-hyprland/*.pkg.tar.*' --exclude='/packaging/arch/hics-hyprland/*.tar.gz' \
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
