#!/usr/bin/env bash
# Uncensor a model with Heretic, on the host and never in the radiance image.
#
# Heretic (https://github.com/Vinay-Umrethe/heretic, AGPL-3.0) is training-free model
# modification: it fits an ablation against refusal-rate and KL-divergence scores and writes a
# new bf16 checkpoint. Radiance cannot do this itself, because rad-convert has no forward pass.
#
# Everything lives under .tmp/ and nothing is installed into the system or the user profile:
#
#   .tmp/heretic-venv     virtual environment with PyTorch, transformers and heretic-llm
#   .tmp/heretic/hf       Hugging Face cache for the source and the modified model
#   .tmp/heretic/work     working directory (Heretic checkpoints, logs)
#
# Usage:
#   ./scripts/uncensor.sh --setup                 create or refresh the environment
#   ./scripts/uncensor.sh <model> [heretic args]  run Heretic on a model id or local directory
#   ./scripts/uncensor.sh --cpu <model>           force a CPU-only PyTorch install first
#   ./scripts/uncensor.sh --torch-index URL ...   use a specific PyTorch wheel index
#
# The default PyTorch index is the ROCm 7.0 build, which carries gfx1201 kernels for the
# Radeon RX 9070 XT and the R9700. Use --cpu on a machine without a supported AMD or NVIDIA GPU.
#
# After Heretic saves a checkpoint, quantise it with radiance as usual, for example:
#   ./scripts/rad-convert.sh <modified-model-dir> -o out/<name>.rad --recipe <recipe> ...
# shellcheck shell=bash

set -euo pipefail

WORKSPACE_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
HERETIC_VENV=${HERETIC_VENV:-$WORKSPACE_ROOT/.tmp/heretic-venv}
HERETIC_HOME=${HERETIC_HOME:-$WORKSPACE_ROOT/.tmp/heretic}
HERETIC_CONFIG=${HERETIC_CONFIG:-$WORKSPACE_ROOT/examples/heretic/uncensor.toml}
DEFAULT_TORCH_INDEX=https://download.pytorch.org/whl/rocm7.0
TORCH_INDEX=${TORCH_INDEX:-$DEFAULT_TORCH_INDEX}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

usage() {
    sed -n '3,26p' "$0" | sed 's/^# \{0,1\}//'
}

prepare_dirs() {
    mkdir -p "$HERETIC_HOME/hf" "$HERETIC_HOME/work" "$HERETIC_HOME/cache" "$HERETIC_HOME/tmp"
}

# The PyTorch wheels are manylinux builds and want a system libstdc++, which NixOS does not
# expose globally. shell.nix exports LD_LIBRARY_PATH, but this script must also work when it is
# run outside the shell, so it resolves the same paths itself and remembers them in the venv.
ld_path_file() {
    printf '%s\n' "$HERETIC_VENV/etc/heretic-ld-path"
}

resolve_ld_library_path() {
    local d
    local -a found=()
    local old_ifs=$IFS
    IFS=:
    for d in ${LD_LIBRARY_PATH:-}; do
        [[ -n $d && -e $d/libstdc++.so.6 ]] && {
            IFS=$old_ifs
            printf '%s\n' "$LD_LIBRARY_PATH"
            return 0
        }
    done
    IFS=$old_ifs

    local cached
    cached=$(ld_path_file)
    if [[ -s $cached ]]; then
        cached=$(head -n 1 -- "$cached")
        [[ -n $cached ]] && {
            printf '%s\n' "$cached"
            return 0
        }
    fi

    command -v nix >/dev/null 2>&1 || return 1
    local spec p
    for spec in stdenv.cc.cc.lib zlib; do
        p=$(nix build --no-link --print-out-paths "nixpkgs#$spec" 2>/dev/null | tail -1) || true
        # The libraries live in the lib subdirectory, exactly as makeLibraryPath resolves them.
        [[ -n $p && -d $p/lib ]] && found+=("$p/lib")
    done
    [[ ${#found[@]} -gt 0 ]] || return 1

    local joined
    joined=$(IFS=:; printf '%s' "${found[*]}")
    mkdir -p -- "$(dirname -- "$(ld_path_file)")"
    printf '%s\n' "$joined" >"$(ld_path_file)"
    printf '%s\n' "$joined"
}

export_ld_library_path() {
    local lp
    lp=$(resolve_ld_library_path) || {
        printf 'warning: no libstdc++ found; PyTorch may fail to import\n' >&2
        return 0
    }
    export LD_LIBRARY_PATH="$lp${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
}

setup() {
    command -v uv >/dev/null 2>&1 ||
        die "uv is not on PATH (run 'nix-shell' first)"
    command -v python3 >/dev/null 2>&1 ||
        die "python3 is not on PATH (run 'nix-shell' first)"

    prepare_dirs
    export UV_CACHE_DIR=$HERETIC_HOME/uv-cache
    export TMPDIR=$HERETIC_HOME/tmp
    export_ld_library_path

    printf 'creating %s\n' "$HERETIC_VENV" >&2
    uv venv --python "$(command -v python3)" "$HERETIC_VENV"

    if [[ $TORCH_INDEX == cpu ]]; then
        printf 'installing CPU PyTorch from PyPI\n' >&2
        uv pip install --python "$HERETIC_VENV/bin/python" torch torchvision
    else
        printf 'installing PyTorch from %s\n' "$TORCH_INDEX" >&2
        uv pip install --python "$HERETIC_VENV/bin/python" \
            --index-url "$TORCH_INDEX" torch torchvision
    fi

    printf 'installing heretic-llm\n' >&2
    uv pip install --python "$HERETIC_VENV/bin/python" heretic-llm

    printf 'done: %s/bin/heretic\n' "$HERETIC_VENV" >&2
}

ensure_setup() {
    [[ -x $HERETIC_VENV/bin/heretic ]] && return 0
    printf 'heretic is not set up yet, installing into %s\n' "$HERETIC_VENV" >&2
    setup
}

run_heretic() {
    ensure_setup
    prepare_dirs

    export HF_HOME=$HERETIC_HOME/hf
    export XDG_CACHE_HOME=$HERETIC_HOME/cache
    export TMPDIR=$HERETIC_HOME/tmp
    export HF_HUB_ENABLE_HF_TRANSFER=1
    export PATH=$HERETIC_VENV/bin:$PATH
    export_ld_library_path

    if [[ -f $HERETIC_CONFIG ]]; then
        export HERETIC_CONFIG_FILE=$HERETIC_CONFIG
        printf 'config: %s\n' "$HERETIC_CONFIG" >&2
    else
        printf 'warning: %s is missing; Heretic will look for config.toml in the working directory\n' \
            "$HERETIC_CONFIG" >&2
    fi

    printf 'cache:  %s\n' "$HERETIC_HOME/hf" >&2
    printf 'work:   %s\n' "$HERETIC_HOME/work" >&2

    cd -- "$HERETIC_HOME/work"
    exec "$HERETIC_VENV/bin/heretic" "$@"
}

main() {
    local mode=run
    local -a args=()

    while [[ $# -gt 0 ]]; do
        case $1 in
            --setup) mode=setup ;;
            --cpu) TORCH_INDEX=cpu ;;
            --torch-index)
                [[ $# -ge 2 ]] || die "--torch-index needs a URL"
                TORCH_INDEX=$2
                shift
                ;;
            --torch-index=*) TORCH_INDEX=${1#*=} ;;
            -h | --help)
                usage
                exit 0
                ;;
            --)
                shift
                args+=("$@")
                break
                ;;
            *)
                args+=("$1")
                ;;
        esac
        shift
    done

    if [[ $mode == setup ]]; then
        setup
        return 0
    fi

    [[ ${#args[@]} -gt 0 ]] ||
        die "no model given; run ./scripts/uncensor.sh --help"

    run_heretic "${args[@]}"
}

main "$@"
