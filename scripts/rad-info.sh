#!/usr/bin/env bash
# Inspect a .rad container with rad-info from the official image.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
rad_run rad-info "$@"
