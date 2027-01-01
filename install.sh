#!/usr/bin/env bash
# Arch installation: one command for dependencies, package and hics units.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
if ((EUID == 0)); then
    printf 'Run ./install.sh as your regular user; it invokes sudo when needed.\n' >&2
    exit 1
fi
# Only the active user's shell decides whether sound is allowed. No audio
# process in the elevated transaction or on dry runs / headless installs.
installer_sound() {
    local qs=/usr/share/hics/qs/bin/hics-qs
    [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} && -x $qs && ${HICS_INSTALL_SILENT:-0} != 1 ]] || return 0
    timeout 1s "$qs" ipc -p /usr/share/hics/shell call installerSounds notify "$1" >/dev/null 2>&1 || :
}
case "${1:-}" in
    --migrate-hyprland) shift; exec "$root/packaging/arch/upgrade-hyprland.sh" "$@" ;;
    --help|-h)
        printf 'Usage:\n  ./install.sh --migrate-hyprland FILE [--dry-run]\n  ./install.sh [--dry-run] [makepkg options]\n  ./install.sh --package FILE [--previous TRUSTED_FILE] [--dry-run]\n\nOffline screen OCR uses Tesseract with English and Russian data from the package dependencies.\nStage Depth uses NumPy and ONNX Runtime from package dependencies since 1.1.1-172. The model downloads only on first use.\nSource installation builds a package and installs all required runtime/build dependencies.\nA prebuilt package needs runtime dependencies only, resolved by pacman.\n'
        exit 0 ;;
    --package)
        prior=
        if [[ ${3:-} == --previous && -n ${4:-} ]]; then
            prior=$4
            set -- "$1" "$2" "${@:5}"
        fi
        [[ $# == 2 || ( $# == 3 && $3 == --dry-run ) ]] || { printf 'Usage: ./install.sh --package FILE [--previous TRUSTED_FILE] [--dry-run]\n' >&2; exit 2; }
        command -v pacman >/dev/null || { printf 'This installer requires Arch Linux and pacman.\n' >&2; exit 1; }
        [[ -f $2 ]] || { printf 'Package not found: %s\n' "$2" >&2; exit 1; }
        package=$(cd -- "$(dirname -- "$2")" && pwd -P)/$(basename -- "$2")
        name=$(pacman -Qqp -- "$package")
        [[ $name == hic-shell ]] || { printf 'Expected hic-shell package, got %s\n' "$name" >&2; exit 1; }
        source "$root/packaging/arch/hyprland-pin.sh"
        pin_status=$(pin_state)
        if [[ $pin_status == legacy ]]; then
            printf 'The old compositor requires one coordinated transaction. Run ./install.sh --migrate-hyprland %q\n' "$package" >&2
            exit 1
        fi
        extras=()
        if [[ $pin_status == absent ]]; then
            fetch_pin
            extras+=("$pin_package")
            if ! pacman -Q hyprland >/dev/null 2>&1; then
                fetch_stock
                extras+=("$stock_package")
            fi
        fi
        if command -v Hyprland >/dev/null; then
            python3 - "$package" <<'PYABI'
import json, subprocess, sys
installed = json.loads(subprocess.check_output(["Hyprland", "--version-json"]))["abiHash"]
built = json.loads(subprocess.check_output(["bsdtar", "-xOf", sys.argv[1], "usr/share/hics/native/native-version.json"]))["abiHash"]
if not installed or installed != built:
    raise SystemExit("Native plugin ABI mismatch. Rebuild hic-shell with the installed Hyprland headers.")
PYABI
        fi
        if [[ -n $prior ]]; then
            [[ -f $prior ]] || { echo 'Missing trusted previous package' >&2; exit 1; }
            old=$(pacman -Q hic-shell)
            [[ $(pacman -Qp -- "$prior") == "$old" ]] || { echo 'Previous package must match the installed hic-shell version' >&2; exit 1; }
            prior_checksum=$(sha256sum < "$prior")
            printf 'Trusted rollback base: %s (%s)\n' "$old" "${prior_checksum%% *}"
        fi
        printf 'Plan: sudo pacman -U -- %q\nRuntime dependencies and hics service hooks are handled by pacman.\n' "$package"
        printf 'No changes made. Checking the local package database.\n'
        plan=$(pacman -Up --print-format '%n %s %l' -- "${extras[@]}" "$package")
        source "$root/packaging/arch/review.sh"
        while true; do
            review_archives "$plan" 0
            if grep -q '^python-onnxruntime[^ ]* ' <<< "$plan"; then
                printf 'Stage Depth uses ONNX Runtime. The 4.6 MB model downloads only on first use.\n'
            fi
            if [[ ${3:-} == --dry-run ]]; then exit 0; fi
            if review_confirm; then break; fi
            plan=$(pacman -Up --print-format '%n %s %l' -- "${extras[@]}" "$package")
        done
        previous=$(pacman -Q hic-shell 2>/dev/null || true)
        checksum=$(sha256sum < "$package")
        started=$(date +%s)
        installer_sound start
        sudo -- pacman -U -- "${extras[@]}" "$package" || {
            status=$?
            installer_sound fail
            exit "$status"
        }
        installer_sound done
        if [[ -x /usr/bin/hics-update-guard ]]; then
            if [[ -n $prior ]] && ! sudo -- /usr/bin/hics-update-guard --seed "${prior_checksum%% *}" "${previous#hic-shell }" < "$prior"; then
                echo 'hics: could not import the previous package; checking the system cache.' >&2
            fi
            guard_args=()
            if grep -q -- '--started' /usr/bin/hics-update-guard; then guard_args=(--started "$started"); fi
            if ! sudo -- /usr/bin/hics-update-guard "${guard_args[@]}" --remember "${checksum%% *}" "${previous#hic-shell }" < "$package"; then
                printf 'hics: installation succeeded but rollback archive registration failed.\n' >&2
            fi
        fi
        printf 'hic-shell installed; its package hook enables the hics services.\n'
        ;;
    *) exec "$root/packaging/arch/build-package.sh" --install "$@" ;;
esac
