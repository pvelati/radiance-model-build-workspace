#!/usr/bin/env bash
# Run rad-convert from the official radiance image.
#
#   ./scripts/rad-convert.sh <input> -o <out.rad> [rad-convert options]
#
# Relative paths are resolved against the current directory and the whole workspace is mounted
# at the same path inside the container. A bare --recipe name (e.g. q38-27b-iq8r.recipe) finds
# the recipe installed in the image.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

args=()
rad_rewrite_recipes args "$@"
rad_run rad-convert "${args[@]}"
