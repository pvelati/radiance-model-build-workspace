#!/usr/bin/env bash
# Shared paths and podman helpers for the conversion wrappers.
#
# The workspace is bind-mounted into the container at the same absolute path it has on the
# host, so every absolute or relative path below the workspace means the same thing on both
# sides. Nothing is copied through a temporary directory.
# shellcheck shell=bash

set -euo pipefail

WORKSPACE_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
MODELS_DIR=${RADIANCE_MODELS_DIR:-$WORKSPACE_ROOT/models}
OUT_DIR=${RADIANCE_OUT_DIR:-$WORKSPACE_ROOT/out}
HF_DIR=${RADIANCE_HF_DIR:-$MODELS_DIR/hf}
PREBUILT_DIR=${RADIANCE_PREBUILT_DIR:-$MODELS_DIR/prebuilt}
RECIPES_DIR=${RADIANCE_RECIPES_DIR:-$WORKSPACE_ROOT/recipes}
RADIANCE_IMAGE=${RADIANCE_IMAGE:-docker.io/stilldeadcode/radiance:2.5.0}

rad_die() {
    printf '%s\n' "error: $*" >&2
    exit 1
}

rad_require_podman() {
    command -v podman >/dev/null 2>&1 ||
        rad_die "podman is not on PATH (run 'nix-shell' or install podman)"
}

rad_image_present() {
    podman image exists "$RADIANCE_IMAGE" >/dev/null 2>&1
}

rad_pull_image() {
    rad_require_podman
    if rad_image_present; then
        return 0
    fi
    [[ ${RADIANCE_SKIP_PULL:-0} == 1 ]] &&
        rad_die "image $RADIANCE_IMAGE is missing and RADIANCE_SKIP_PULL=1"
    printf 'pulling %s ...\n' "$RADIANCE_IMAGE" >&2
    podman pull "$RADIANCE_IMAGE"
}

# Append --volume for a directory unless it is already covered by the workspace mount.
rad_mount() {
    local dir=$1 mode=${2:-rw}
    local -n _vols=$3
    [[ -d $dir ]] || return 0
    case "$dir" in
        "$WORKSPACE_ROOT" | "$WORKSPACE_ROOT"/*) return 0 ;;
    esac
    _vols+=("--volume" "$dir:$dir:$mode")
}

# rad_run <tool> [args...]
#
# Runs one of the installed radiance tools from the official image. Extra host directories can
# be exposed with RADIANCE_EXTRA_MOUNTS ('/a:/a:/ro /b:/b'); set RADIANCE_PODMAN_GPU=1 to pass
# the AMD device nodes through (only useful on a host with a working amdgpu/ROCm userspace).
rad_run() {
    local tool=$1
    shift

    rad_require_podman
    rad_pull_image

    mkdir -p "$MODELS_DIR" "$HF_DIR" "$PREBUILT_DIR" "$OUT_DIR"

    local -a volumes=("--volume" "$WORKSPACE_ROOT:$WORKSPACE_ROOT")
    rad_mount "$MODELS_DIR" rw volumes
    rad_mount "$OUT_DIR" rw volumes
    rad_mount "$HF_DIR" rw volumes
    rad_mount "$PREBUILT_DIR" rw volumes
    rad_mount "$RECIPES_DIR" ro volumes
    case "$PWD" in
        "$WORKSPACE_ROOT" | "$WORKSPACE_ROOT"/*) ;;
        *) volumes+=("--volume" "$PWD:$PWD") ;;
    esac

    if [[ -n ${RADIANCE_EXTRA_MOUNTS:-} ]]; then
        local -a extra
        # Deliberate word splitting: the value is a whitespace-separated list of mount specs.
        read -r -a extra <<<"$RADIANCE_EXTRA_MOUNTS"
        local spec
        for spec in "${extra[@]}"; do
            volumes+=("--volume" "$spec")
        done
    fi

    local -a envs=()
    local name
    for name in OMP_NUM_THREADS CALIB HF_TOKEN; do
        if [[ -n ${!name:-} ]]; then
            envs+=("--env" "$name")
        fi
    done

    local -a devices=()
    if [[ ${RADIANCE_PODMAN_GPU:-0} == 1 ]]; then
        devices=(
            --device /dev/kfd
            --device /dev/dri
            --group-add keep-groups
            --security-opt seccomp=unconfined
        )
    fi

    local -a tty=()
    if [[ -t 0 && -t 1 ]]; then
        tty=(-t)
    fi

    exec podman run --rm -i "${tty[@]}" \
        --userns=keep-id \
        --workdir "$PWD" \
        "${volumes[@]}" \
        "${envs[@]}" \
        "${devices[@]}" \
        --entrypoint "$tool" \
        "$RADIANCE_IMAGE" "$@"
}

# Resolve a bare recipe name against the synced ./recipes directory. This makes
#   --recipe q38-27b-iq8r.recipe
# work from any directory while still allowing an explicit path such as
#   --recipe recipes/q38-27b-iq8r.recipe
rad_rewrite_recipes() {
    local -n out=$1
    shift
    while (($#)); do
        if [[ $1 == --recipe && $# -ge 2 && $2 != */* && -f $RECIPES_DIR/$2 ]]; then
            out+=(--recipe "$RECIPES_DIR/$2")
            shift 2
        elif [[ $1 == --recipe && $# -ge 2 && $2 != */* ]]; then
            rad_die "recipe '$2' is not in $RECIPES_DIR (run ./scripts/sync-recipes.sh)"
        else
            out+=("$1")
            shift
        fi
    done
}
