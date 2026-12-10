#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: download_product.sh START_DATE END_DATE OUTPUT_DIR VARIABLE

Dates use inclusive YYYY-MM-DD format. Supported variables:
  ndvi, lai, lst, fapar, fvc, evpt, all

Example:
  bash scripts/download_scripts/http_scripts/download_product.sh \
    2020-01-01 2020-01-31 data/ndvi ndvi

Use "all" to download every variable sequentially into a separate subfolder.

NDVI is dekadal; it downloads products whose nominal dates (01, 11, 21)
fall within the requested date range.
USAGE
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
    usage
    exit 0
fi

if [[ $# -ne 4 ]]; then
    usage >&2
    exit 2
fi

START_DATE="$1"
END_DATE="$2"
OUTPUT_DIR="$3"
VARIABLE="$(printf '%s' "$4" | tr '[:upper:]' '[:lower:]')"

valid_date() {
    [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [[ "$(date -d "$1" +%F 2>/dev/null)" == "$1" ]]
}

if ! valid_date "$START_DATE"; then
    echo "Error: invalid start date '$START_DATE'; expected YYYY-MM-DD" >&2
    exit 2
fi
if ! valid_date "$END_DATE"; then
    echo "Error: invalid end date '$END_DATE'; expected YYYY-MM-DD" >&2
    exit 2
fi
if [[ "$START_DATE" > "$END_DATE" ]]; then
    echo "Error: start date must be on or before end date" >&2
    exit 2
fi
if [[ -z "$OUTPUT_DIR" ]]; then
    echo "Error: output directory must not be empty" >&2
    exit 2
fi

case "$VARIABLE" in
    ndvi|lai|lst|fapar|fvc|evpt)
        MODULE="${VARIABLE}.sh"
        ;;
    all)
        MODULE="all"
        ;;
    *)
        echo "Error: unsupported variable '$4' (choose ndvi, lai, lst, fapar, fvc, evpt, or all)" >&2
        exit 2
        ;;
esac

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$OUTPUT_DIR" != /* ]]; then
    OUTPUT_DIR="$PWD/$OUTPUT_DIR"
fi

export DOWNLOAD_START_DATE="$START_DATE"
export DOWNLOAD_END_DATE="$END_DATE"
export DOWNLOAD_OUTPUT_DIR="$OUTPUT_DIR"

if [[ "$VARIABLE" == all ]]; then
    failed=0
    for product in ndvi lai lst fapar fvc evpt; do
        echo "Starting $product download"
        if DOWNLOAD_OUTPUT_DIR="$OUTPUT_DIR/$product" bash "$SCRIPT_DIR/$product.sh"; then
            continue
        else
            status=$?
            echo "Error: $product download failed (exit status $status)" >&2
            failed=1
        fi
    done
    exit "$failed"
fi

exec bash "$SCRIPT_DIR/$MODULE"