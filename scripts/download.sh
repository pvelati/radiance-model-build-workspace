#!/usr/bin/env bash
# Download a Hugging Face repository into the workspace.
#
#   ./scripts/download.sh openbmb/MiniCPM5-2B
#   ./scripts/download.sh Qwen/Qwen3.8-27B models/hf/qwen3.8-27b main
#
# The destination defaults to models/hf/<org>/<repo>. Set HF_TOKEN for gated or private repos.
# Downloads are resumable and verified by the vendored hfget.sh.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

if (($# < 1 || $# > 3)); then
    printf 'usage: %s <org/repo> [destination] [revision]\n' "$(basename -- "$0")" >&2
    exit 2
fi

repo=$1
dest=${2:-$HF_DIR/$repo}
revision=${3:-${HF_REVISION:-main}}

[[ $repo == */* ]] || rad_die "expected a Hugging Face repo id such as org/name, got '$repo'"
[[ $revision != "" ]] || rad_die "revision must not be empty"

mkdir -p "$(dirname -- "$dest")"
exec "$WORKSPACE_ROOT/scripts/hfget.sh" "$repo" "$dest" "$revision"
