#!/usr/bin/env bash
# Arch installation: one command for dependencies, package and hics units.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
if ((EUID == 0)); then
    printf 'Run ./install.sh as your regular user; it invokes sudo when needed.\n' >&2
    exit 1
fi
case "${1:-}" in
    --help|-h)
        printf 'Usage:\n  ./install.sh [--dry-run] [makepkg options]\n  ./install.sh --package FILE [--previous TRUSTED_FILE] [--dry-run]\n\nOffline screen OCR uses Tesseract with English and Russian data from the package dependencies.\nSource installation builds a package and installs all required runtime/build dependencies.\nA prebuilt package needs runtime dependencies only, resolved by pacman.\n'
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
        if [[ -n $prior ]]; then
            [[ -f $prior ]] || { echo 'Missing trusted previous package' >&2; exit 1; }
            old=$(pacman -Q hic-shell)
            [[ $(pacman -Qp -- "$prior") == "$old" ]] || { echo 'Previous package must match the installed hic-shell version' >&2; exit 1; }
            prior_checksum=$(sha256sum < "$prior")
            printf 'Trusted rollback base: %s (%s)\n' "$old" "${prior_checksum%% *}"
        fi
        printf 'Plan: sudo pacman -U -- %q\nRuntime dependencies and hics service hooks are handled by pacman.\n' "$package"
        printf 'No changes made. Checking the local package database.\n'
        plan=$(pacman -Up --print-format '%n %s' -- "$package")
        total=0
        while read -r dependency bytes; do
            [[ -n $dependency && $dependency != hic-shell ]] || continue
            [[ $bytes =~ ^[0-9]+$ ]] || { printf 'Unknown archive size for %s.\n' "$dependency" >&2; exit 1; }
            printf '  %s (%s bytes)\n' "$dependency" "$bytes"
            total=$((total + bytes))
        done <<< "$plan"
        printf 'Dependency archives: %s bytes before cache reuse. The local package is excluded.\n' "$total"
        printf 'Estimated dependency archives: %d.%02d MiB\n' "$((total / 1048576))" "$((total % 1048576 * 100 / 1048576))"
        if [[ ${3:-} == --dry-run ]]; then exit 0; fi
        previous=$(pacman -Q hic-shell 2>/dev/null || true)
        checksum=$(sha256sum < "$package")
        started=$(date +%s)
        sudo -- pacman -U -- "$package"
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
