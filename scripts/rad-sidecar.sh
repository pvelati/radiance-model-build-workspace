#!/usr/bin/env bash
# Run rad-sidecar from the official image (quantise selected weights of an existing .rad).
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

args=()
rad_rewrite_recipes args "$@"
rad_run rad-sidecar "${args[@]}"
