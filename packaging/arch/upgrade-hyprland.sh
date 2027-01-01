#!/usr/bin/env bash
# Migrate the old compositor and its dependent shell in one pacman transaction.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
[[ $# == 1 || ( $# == 2 && $2 == --dry-run ) ]] || {
    echo 'Usage: upgrade-hyprland.sh hic-shell.pkg.tar.zst [--dry-run]' >&2; exit 2;
}
shell=$(realpath -e -- "$1")
[[ $(pacman -Qqp -- "$shell") == hic-shell ]] || exit 1
source "$root/packaging/arch/hyprland-pin.sh"
fetch_pin
fetch_stock
compositor=$stock_package
targets=(hyprgraphics hyprlock hyprtoolkit hyprland-guiutils)
plan=$(pacman -Spdd --print-format '%n %v %f %h' -- "${targets[@]}")
[[ $plan == *"hyprgraphics 0.9.0-"* ]] || { echo 'Repository lacks matching hyprgraphics 0.9.0' >&2; exit 1; }
printf '%s\n' "$plan"
cache=/var/cache/pacman/pkg
if [[ ${2:-} == --dry-run ]]; then
    cache=${HICS_ARCHIVE_CACHE:-$cache}
else
    sudo -- pacman -Swdd --cachedir "$cache" -- "${targets[@]}"
fi
archives=()
while read -r name version file hash; do
    path="$cache/$file"
    [[ -f $path ]] || { echo "Missing cached archive for ABI check: $path" >&2; exit 1; }
    [[ $(sha256sum < "$path") == "$hash  -" ]] || { echo "Checksum mismatch: $name" >&2; exit 1; }
    archives+=("$path")
done <<< "$plan"
[[ ${#archives[@]} == ${#targets[@]} ]]
archives+=("$compositor" "$pin_package")
PYTHONPATH="$root/distribution" python3 - "$shell" "$compositor" <<'PY'
import json, subprocess, sys
from check_headers import version_abi
def read(path, member):
    return subprocess.check_output(['bsdtar', '-xOf', path, member], text=True)
expected = json.loads(read(sys.argv[1], 'usr/share/hics/native/native-version.json'))['abiHash']
if version_abi(read(sys.argv[2], 'usr/include/hyprland/src/version.h')) != expected:
    raise SystemExit('Shell and repository Hyprland have different ABIs. Rebuild in a clean Arch environment.')
print('Matching native ABI:', expected)
PY
if [[ ${2:-} == --dry-run ]]; then
    # -Up skips conflict resolution and therefore still sees the old
    # compositor's SONAME dependencies. Exercise the real resolver privately.
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    mkdir "$tmp/root" "$tmp/db"
    cp -a /var/lib/pacman/{local,sync} "$tmp/db/"
    echo 'Simulating only, on a disposable copy of the package database.'
    printf 'y\ny\n' | fakeroot pacman --root "$tmp/root" --dbpath "$tmp/db" \
        --dbonly --noscriptlet -U -- "${archives[@]}" "$shell"
    pacman --dbpath "$tmp/db" -Q hyprland hics-hyprland hic-shell
else
    sudo -- pacman -U -- "${archives[@]}" "$shell"
    echo 'Log out and back in to start the new compositor.'
fi
