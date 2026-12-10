#!/bin/bash

# script to download daily LAI DATA from the LSA SAF data access service

# src="https://datalsasaf.lsasvcs.ipma.pt/PRODUCTS/MSG-IODC/MDLAI/NETCDF"
src="https://datalsasaf.lsasvcs.ipma.pt/PRODUCTS/MSG/MLST/NETCDF"
START_YEAR="${1:-2010}"
START_DATE="${DOWNLOAD_START_DATE:-${START_YEAR}-01-01}"
END_DATE="${DOWNLOAD_END_DATE:-$(date +%F)}"
OUT_DIR="${DOWNLOAD_OUTPUT_DIR:-${2:-lst_new}}"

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
        month_dir="${y}-${m}"
        mkdir -p "$month_dir"

        data="$( wget -q -O- "${src}/${y}/${m}/${d}/" --user="$USERNAME" --password="$PASSWORD" 2>>"$LOG_FILE" )"
        [ -z "$data" ] || {
                echo "$data" | tr "\"" "\n" | grep "${y}/${m}/${d}" | while read url ; do
                        dt="$( basename "$url" | awk -F_ '{ print $6 }')"
                        day="$( date +%Y%m%d --date="${dt:0:4}-${dt:4:2}-${dt:6:2}" )"

                        echo "$(echo "$src" | cut -f -3 -d "/")${url}" "${month_dir}/"
                done
        }
        current_date="$(date -d "$current_date +1 day" +%F)"
done

) | download_queue nc
download_status=$?
if ((download_status != 0)); then
        log "One or more downloads failed"
        exit "$download_status"
fi
log "Download processing finished"
