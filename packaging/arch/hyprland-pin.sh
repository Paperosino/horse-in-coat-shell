#!/usr/bin/env bash
# Sourced by the Arch installers. Trust the checked-in digests, not the mirror.
pin_version=0.57.2-7
pin_release="https://github.com/Paperosino/horse-in-coat-shell/releases/download/hics-hyprland-$pin_version"
pin_cache="${XDG_CACHE_HOME:-$HOME/.cache}/hics/packages"
pin_package="$pin_cache/hics-hyprland-$pin_version-any.pkg.tar.zst"
stock_package="$pin_cache/hyprland-0.57.2-6-x86_64.pkg.tar.zst"

pin_state() {
    local installed
    if ! installed=$(pacman -Q hics-hyprland 2>/dev/null); then echo absent
    elif [[ $installed == "hics-hyprland $pin_version" ]]; then echo current
    else echo legacy
    fi
}

fetch_pinned_archive() (
    set -eu
    local path=$1 hash=$2 tmp
    if [[ -f $path && $(sha256sum < "$path") == "$hash  -" ]]; then return 0; fi
    mkdir -p -- "$pin_cache"
    tmp=$(mktemp "$pin_cache/download.XXXXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 --connect-timeout 15 --max-time 240 \
        "$pin_release/${path##*/}" -o "$tmp"
    [[ $(sha256sum < "$tmp") == "$hash  -" ]] || { echo "Invalid GitHub archive: ${path##*/}" >&2; exit 1; }
    mv -fT -- "$tmp" "$path"
)

fetch_pin() {
    fetch_pinned_archive "$pin_package" 3529ad035b7df82f9994a1fd8d984091e7527401ff4a9717cf07779d4142e60e
}

fetch_stock() {
    fetch_pinned_archive "$stock_package" d19592c7adbf335efdd75afb310798846c60f9d8dc80da6594fb944042765e66
}
