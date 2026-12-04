#!/usr/bin/env bash
# Run rad-tune from the official image (tune kernels for a converted container on AMD hardware).
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
rad_run rad-tune "$@"
