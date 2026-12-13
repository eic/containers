#!/bin/bash
## Forwarder to the eic-shell installer (https://github.com/eic/eic-shell).
## Download it completely before running it, so that a failed or interrupted
## download fails here instead of running a truncated script.
set -euo pipefail

url=https://github.com/eic/eic-shell/raw/main/install.sh
if ! script=$(curl --fail --silent --show-error --location "${url}"); then
  echo "Error: could not download ${url}" >&2
  exit 1
fi
exec bash -c "${script}" install.sh "$@"
