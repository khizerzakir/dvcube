#!/bin/bash

# script to download 10 day NDVI from the LSA SAF data access service

# Usage: ./ndvi.sh [START_YEAR] [END_YEAR] [OUTPUT_DIR]
# Example: ./ndvi.sh 2010 2024 ndvi

# src="https://datalsasaf.lsasvcs.ipma.pt/PRODUCTS/MSG-IODC/MDLAI/NETCDF"
src="https://datalsasaf.lsasvcs.ipma.pt/PRODUCTS/EPS/ENDVI10/NETCDF"
if [[ -n "${DOWNLOAD_START_DATE:-}" ]]; then
        START_DATE="$DOWNLOAD_START_DATE"
        END_DATE="$DOWNLOAD_END_DATE"
else
        START_YEAR="${1:-2010}"
        END_YEAR="${2:-$(date +%Y)}"
        START_DATE="${START_YEAR}-01-01"
        END_DATE="${END_YEAR}-12-31"
fi
OUT_DIR="${DOWNLOAD_OUTPUT_DIR:-${3:-ndvi}}"

# Load credentials from .env (next to script or its parent dir)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
for ENV_CAND in "$SCRIPT_DIR/.env" "$SCRIPT_DIR/../.env"; do
  if [ -f "$ENV_CAND" ]; then
    set -a
    # shellcheck source=/dev/null
    . "$ENV_CAND"
    set +a
    break
  fi
done
if [ -z "${USERNAME:-}" ] || [ -z "${PASSWORD:-}" ]; then
  echo "Error: USERNAME or PASSWORD not set after loading .env" >&2
  exit 1
fi

mkdir -p "$OUT_DIR" ; cd "$OUT_DIR"
LOG_FILE="$PWD/download.log"
MAX_PARALLEL_DOWNLOADS="${MAX_PARALLEL_DOWNLOADS:-4}"
if ! [[ "$MAX_PARALLEL_DOWNLOADS" =~ ^[1-9][0-9]*$ ]]; then
        echo "Error: MAX_PARALLEL_DOWNLOADS must be a positive integer" >&2
        exit 2
fi
source "$SCRIPT_DIR/http_common.sh"
log "Download started (parallel limit: $MAX_PARALLEL_DOWNLOADS)"

(
current_date="$START_DATE"
while [[ "$current_date" < "$END_DATE" || "$current_date" == "$END_DATE" ]]; do
        y="${current_date:0:4}"
        m="${current_date:5:2}"
        d="${current_date:8:2}"
        if [[ "$d" == "01" || "$d" == "11" || "$d" == "21" ]]; then
                month_dir="${y}-${m}"
                mkdir -p "$month_dir"

                data="$( wget -q -O- "${src}/${y}/${m}/${d}/" --user="$USERNAME" --password="$PASSWORD" 2>>"$LOG_FILE" )"
                [ -z "$data" ] || {
                        echo "$data" | tr "\"" "\n" | grep "${y}/${m}/${d}" | grep -Ei '\.nc([?#].*)?$' | while read url ; do
                                echo "$(echo "$src" | cut -f -3 -d "/")${url}" "${month_dir}/"
                        done
                }
        fi
        current_date="$(date -d "$current_date +1 day" +%F)"
done

) | download_queue nc
download_status=$?

if ((download_status != 0)); then
        log "One or more downloads failed"
        exit "$download_status"
fi
log "Download processing finished"
