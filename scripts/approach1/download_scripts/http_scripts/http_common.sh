#!/usr/bin/env bash

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG_FILE"
}

download_queue() {
    local accept="$1"
    local line url dir file url_path pid status failed=0 skipped=0
    local -a pids=() urls=()

    while IFS= read -r line; do
        read -r url dir <<< "$line"
        [[ -n "$url" && -n "$dir" ]] || continue

        url_path="${url%%\?*}"
        url_path="${url_path%%\#*}"
        file="${url_path##*/}"
        if [[ -f "$dir/$file" ]]; then
            skipped=$((skipped + 1))
            continue
        fi

        mkdir -p "$dir"
        log "Downloading to directory: $dir"
        log "URL: $url"
        wget -N "$url" --user="$USERNAME" --password="$PASSWORD" \
            --accept="$accept" -P "$dir" >>"$LOG_FILE" 2>&1 &
        pids+=("$!")
        urls+=("$url")

        if ((${#pids[@]} >= MAX_PARALLEL_DOWNLOADS)); then
            pid="${pids[0]}"
            url="${urls[0]}"
            if wait "$pid"; then
                log "Download completed: $url"
            else
                status=$?
                log "Download failed (exit status $status): $url"
                failed=1
            fi
            pids=("${pids[@]:1}")
            urls=("${urls[@]:1}")
        fi
    done

    while ((${#pids[@]} > 0)); do
        pid="${pids[0]}"
        url="${urls[0]}"
        if wait "$pid"; then
            log "Download completed: $url"
        else
            status=$?
            log "Download failed (exit status $status): $url"
            failed=1
        fi
        pids=("${pids[@]:1}")
        urls=("${urls[@]:1}")
    done

    if ((skipped > 0)); then
        log "Skipped $skipped existing file(s)"
    fi
    return "$failed"
}
