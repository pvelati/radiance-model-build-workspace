#!/usr/bin/env bash
# Run the radiance server from the official image, e.g. for a calibration pass:
#   ./scripts/radiance.sh --config examples/inkling-2-mini-uncensored/calib.yaml --check
#   ./scripts/radiance.sh --config examples/inkling-2-mini-uncensored/calib.yaml
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
rad_run radiance "$@"
