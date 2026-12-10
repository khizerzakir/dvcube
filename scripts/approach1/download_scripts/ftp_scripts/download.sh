#!/usr/bin/env bash
set -euo pipefail

command -v wget >/dev/null 2>&1 || { echo "wget is required" >&2; exit 1; }

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
for env_file in "$SCRIPT_DIR/.env" "$SCRIPT_DIR/../.env"; do
    if [[ -f "$env_file" ]]; then
        set -a
        . "$env_file"
        set +a
        break
    fi
done
if [[ -z "${USERNAME:-}" || -z "${PASSWORD:-}" ]]; then
    echo "Error: USERNAME and PASSWORD must be set in .env" >&2
    exit 1
fi

mkdir -p sm
cd sm
LOG_FILE="$PWD/download.log"
log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG_FILE"
}

filter_wget_output() {
    local year="$1" line url_path path reason lower_line current_url="" results=0

    while IFS= read -r line; do
        if [[ "$line" == *"URL:"* ]]; then
            url_path="${line#*URL:}"
            case "$line" in
                *" -> "*)
                    path="${line#* -> \"}"
                    path="${path%%\"*}"
                    printf 'SUCCESS %s/%s\n' "$year" "${path##*/}"
                    results=$((results + 1))
                    current_url=""
                    continue
                    ;;
                *"ERROR "*)
                    url_path="${url_path%% ERROR*}"
                    reason="${line##*ERROR }"
                    printf 'FAILED %s/%s: %s\n' "$year" "${url_path##*/}" "$reason"
                    results=$((results + 1))
                    current_url=""
                    continue
                    ;;
                *:)
                    current_url="${url_path%:}"
                    continue
                    ;;
            esac
        fi

        lower_line="${line,,}"
        if [[ "$lower_line" =~ error|failed|timed\ out|refused|denied|unable|cannot ]]; then
            reason="$line"
            if [[ "$reason" =~ ^[0-9-]+[[:space:]]+[0-9:]+[[:space:]]+(.*)$ ]]; then
                reason="${BASH_REMATCH[1]}"
            fi
            reason="${reason#ERROR }"
            if [[ -n "$current_url" ]]; then
                printf 'FAILED %s/%s: %s\n' "$year" "${current_url##*/}" "$reason"
            else
                printf 'FAILED %s: %s\n' "$year" "$reason"
            fi
            results=$((results + 1))
            current_url=""
        fi
    done

    if ((results == 0)); then
        printf 'No new files for year %s\n' "$year"
    fi
}

download_year() {
    local year="$1"
    local url="ftp://ftphsaf.meteoam.it/h142/h142/netCDF4/${year}/"

    wget -r --no-clobber --no-verbose --show-progress --output-file=- \
        -nH --no-parent --cut-dirs=4 --reject 'index.html*' -t 3 --wait=1 \
        --user="$USERNAME" --password="$PASSWORD" -P "$year" "$url" |
        filter_wget_output "$year"
}

YEARS=(2019 2020 2021)
MAX_PARALLEL_DOWNLOADS="${MAX_PARALLEL_DOWNLOADS:-3}"
if ! [[ "$MAX_PARALLEL_DOWNLOADS" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: MAX_PARALLEL_DOWNLOADS must be a positive integer" >&2
    exit 2
fi

PIDS=()
ACTIVE_YEARS=()
DOWNLOAD_FAILED=0
wait_for_oldest() {
    local pid="${PIDS[0]}"
    local year="${ACTIVE_YEARS[0]}"
    local status
    if wait "$pid"; then
        status=0
    else
        status=$?
        log "Year $year failed (wget exit status $status)"
        DOWNLOAD_FAILED=1
    fi
    PIDS=("${PIDS[@]:1}")
    ACTIVE_YEARS=("${ACTIVE_YEARS[@]:1}")
}

for year in "${YEARS[@]}"; do
    while ((${#PIDS[@]} >= MAX_PARALLEL_DOWNLOADS)); do
        wait_for_oldest
    done
    mkdir -p "$year"
    log "Starting year $year"
    (download_year "$year" | tee -a "$LOG_FILE") &
    PIDS+=("$!")
    ACTIVE_YEARS+=("$year")
done

while ((${#PIDS[@]} > 0)); do
    wait_for_oldest
done

if ((DOWNLOAD_FAILED)); then
    log "Download run finished with failures"
else
    log "Download run finished successfully"
fi
exit "$DOWNLOAD_FAILED"
