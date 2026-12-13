# Shared read-only transaction summary. pacman emits package name, bytes and URL.
review_archives() {
    local plan=$1 source_bytes=$2 name bytes url dir file
    local count=0 total=0 cached=0
    local -a caches=()
    if command -v pacman-conf >/dev/null; then
        mapfile -t caches < <(pacman-conf CacheDir)
    fi
    while read -r name bytes url; do
        [[ -n $name && $name != hic-shell ]] || continue
        [[ $bytes =~ ^[0-9]+$ ]] || { printf 'Invalid size for %s\n' "$name" >&2; return 1; }
        printf '  %s (%s bytes)\n' "$name" "$bytes"
        ((count+=1))
        total=$((total + bytes))
        file=${url##*/}
        [[ -n $file ]] || continue
        for dir in "${caches[@]}"; do
            if [[ -f $dir/$file && $(stat -c %s -- "$dir/$file") == "$bytes" ]]; then
                cached=$((cached + bytes))
                break
            fi
        done
    done <<< "$plan"
    printf 'Missing packages: %d\nDependency archives: %d bytes before cache reuse.\n' "$count" "$total"
    printf 'Cached: %d bytes. Additional source assets: %d bytes.\n' "$cached" "$source_bytes"
    local net=$((total - cached + source_bytes))
    printf 'Estimated download: %d bytes (%d.%02d MiB)\n' "$net" "$((net/1048576))" "$((net%1048576*100/1048576))"
}

review_confirm() {
    [[ -t 0 ]] || return 0
    local answer
    while true; do
        printf 'Начать установку [y], повторить расчёт [r], выйти [Enter]? '
        read -r answer || answer=
        case "$answer" in
            y|Y|д|Д) return 0 ;;
            r|R) return 1 ;;
            *) printf 'Выход. Ничего не изменено.\n'; exit 0 ;;
        esac
    done
}
