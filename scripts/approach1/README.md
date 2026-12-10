# Scripts

This folder contains data download and preprocessing scripts. The FTP
downloader is described in detail below; other scripts are grouped by their
purpose. Read each script's options and update its paths/configuration before
running it on real data.

## FTP soil-moisture download

Script: `download_scripts/ftp_scripts/download.sh`

### Requirements and credentials

- Bash and `wget`
- A valid account for the FTP data service
- `USERNAME` and `PASSWORD` set in a `.env` file beside `download.sh` or in
  `download_scripts/.env`

Keep credentials private and do not commit `.env` files. The script checks
that both variables are set before starting.

### Run

From the approach1 folder:

```bash
bash scripts/download_scripts/ftp_scripts/download.sh
```

This is a live download; the script has no dry-run option. Before starting,
check your credentials, network access, and available disk space.

The script downloads from the configured FTP
directory. It creates one local directory per year under:

```text
scripts/download_scripts/ftp_scripts/sm/
```

### Parallel downloads

The script runs separate recursive `wget` downloads for each year. It starts
up to three years at once by default, then waits for active jobs as needed.
Set `MAX_PARALLEL_DOWNLOADS` to a positive integer to lower or raise that
limit:

```bash
# Run one year at a time
MAX_PARALLEL_DOWNLOADS=1 bash scripts/download_scripts/ftp_scripts/download.sh

# Run at most two years at once
MAX_PARALLEL_DOWNLOADS=2 bash scripts/download_scripts/ftp_scripts/download.sh
```

There are currently only three configured years, so values above three do not
start additional jobs. If the server or your network is slow or rejects
concurrent requests, reduce the limit to `1`.

The script waits for all started downloads, reports failed years, and returns a
nonzero exit status if any year fails.

### Log file

Each run appends timestamped status messages and concise per-file results to:

```text
scripts/download_scripts/ftp_scripts/sm/download.log
```

The year start/completion status is also printed in the terminal. Wget's
transfer progress is shown in the terminal only; the log records successful
filenames and failures with their reasons, not transfer details. Existing files
are skipped, so a year with no missing files is reported as `No new files`.

### Check syntax without downloading

This checks Bash syntax only and does not contact any data server:

```bash
for script in \
  scripts/download_scripts/ftp_scripts/download.sh \
  scripts/download_scripts/http_scripts/*.sh
do
  bash -n "$script" || exit 1
done
```

## HTTP product downloads

The HTTP downloader is split into a user-facing wrapper and a shared helper;
they have different jobs and are not duplicates:

- `download_scripts/http_scripts/download_product.sh` is the command to run.
  It validates the date range and variable, then selects the matching
  product-specific script.
- `download_scripts/http_scripts/http_common.sh` is a library sourced by the
  product scripts. It provides shared logging and the parallel download queue,
  so that behavior does not need to be copied into every product script. Do
  not run this helper directly.

The selected product script builds the product-specific URLs and date list,
then passes those downloads to `http_common.sh`. This keeps one simple command
for users while keeping product URL/date rules separate from shared download
behavior.

```bash
bash scripts/download_scripts/http_scripts/download_product.sh \
  START_DATE END_DATE OUTPUT_DIR VARIABLE
```

- Dates must be valid `YYYY-MM-DD` values; both ends of the range are included.
- `OUTPUT_DIR` may be absolute or relative to your current working directory.
- Supported variables are `ndvi`, `lai`, `lst`, `fapar`, `fvc`, and `evpt`
  (case-insensitive). Use `all` to run every product sequentially.
- NDVI is dekadal: it downloads files whose nominal dates (the 1st, 11th, or
  21st) fall within the requested range, from the `NETCDF` endpoint. The other
  products are checked daily.

For one variable, NetCDF files are stored directly in a `YYYY-MM` folder under
`OUTPUT_DIR`, without year/month/day subfolders. For example:

```text
data/ndvi/2020-01/*.nc
```

With `all`, each product gets its own subfolder to avoid mixing files:

```text
data/ndvi/2020-01/*.nc
data/lai/2020-01/*.nc
...
```

Existing files with the same name in that month folder are skipped. The
downloader logs a count of skipped files; it does not move files from the old
`YYYY/MM/DD` layout, so those files will be downloaded into the new layout.

Example:

```bash
bash scripts/download_scripts/http_scripts/download_product.sh \
  2020-01-01 2020-01-31 data/ndvi ndvi
```

Download all six variables for the same date range with one command:

```bash
bash scripts/download_scripts/http_scripts/download_product.sh \
  2020-01-01 2020-01-31 data all
```

Products run one after another; each product still downloads up to
`MAX_PARALLEL_DOWNLOADS` files at a time. This avoids starting all six
product queues concurrently. In `all` mode, each product's log is saved in
`OUTPUT_DIR/<variable>/download.log`.

For the built-in usage details:

```bash
bash scripts/download_scripts/http_scripts/download_product.sh --help
```

The product-specific scripts in `download_scripts/http_scripts/` remain
available for direct or legacy use, but the wrapper is the recommended way to
provide an inclusive date range and select a variable.

The HTTP scripts require `wget` and `USERNAME`/`PASSWORD` in a `.env` file
beside the product scripts or in `download_scripts/`. Keep credentials private.
This command performs a live download; it does not have a dry-run mode.

Downloads are parallelized, with a default limit of four active files. Lower
the limit if the server or network has trouble with concurrent requests:

```bash
MAX_PARALLEL_DOWNLOADS=2 \
  bash scripts/download_scripts/http_scripts/download_product.sh \
  2020-01-01 2020-01-31 data/ndvi ndvi
```

For a single variable, timestamped status messages, URLs, wget output, and
failures are appended to `OUTPUT_DIR/download.log`. The `OUTPUT_DIR` is created
if needed.

## Processing

- `processing_scripts/ndvi_img_nc.sh` converts NDVI `.img` files to NetCDF
  using GDAL and `processing_scripts/metadata.py`. See its usage with
  `bash scripts/processing_scripts/ndvi_img_nc.sh --help`.
- `processing_scripts/gdal/` contains daily GDAL and CDO grid-processing
  scripts plus sample configuration and grid files. Review
  `config_simple.txt` and update its input/output paths before running. These
  commands process data and require the corresponding GDAL or CDO tools:

  ```bash
  cd scripts/processing_scripts/gdal
  bash daily_gdal.sh config_simple.txt
  # Or:
  bash daily_cdo.sh config_simple.txt
  ```

- `processing_scripts/archive/` contains older workflows and benchmarks; use
  these only after reviewing their requirements and configuration.

Some older scripts may have line-ending or syntax issues. Check the specific
script with `bash -n path/to/script` before running it.
