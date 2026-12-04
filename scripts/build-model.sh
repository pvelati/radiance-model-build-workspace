#!/usr/bin/env bash
# Build a .rad container from a catalog entry: download the checkpoint(s), apply the recipe and
# invoke rad-convert from the official image.
#
#   ./scripts/build-model.sh --list
#   ./scripts/build-model.sh minicpm5-2b-iq8r
#   ./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --plan
#   ./scripts/build-model.sh q38-27b-iq8r-dflash --calib /data/calib/qwen38
#
# The catalog is models/catalog.json. Recipes come from ./recipes (run ./scripts/sync-recipes.sh
# first). Downloads land in models/hf/<repo>, outputs in out/.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

catalog=${RADIANCE_CATALOG:-$WORKSPACE_ROOT/models/catalog.json}
list=0
plan=0
download_only=0
no_download=0
dry_run=0
force=0
refresh=0
source_override=""
draft_override=""
out_override=""
revision=""
calib=${CALIB:-}
extra_sets=()
extra_args=()
id=""

usage() {
    cat <<'EOF'
usage: build-model.sh [options] <catalog-id>

  --list               list catalog entries
  --plan               run rad-convert --plan-only (after downloading)
  --download-only      fetch the source and draft, do not convert
  --no-download        require the checkpoints to be present already
  --refresh            ask hfget to re-check the Hugging Face listing
  --source DIR         use a local source checkpoint instead of downloading
  --draft DIR          use a local draft checkpoint instead of downloading
  --out PATH           output file, or directory for the catalog's output name
  --calib DIR          calibration directory for recipes that need CALIB
  --revision REF       override the Hugging Face revision for source and draft
  --set KEY=VALUE      extra rad-convert --set (repeatable)
  --force              overwrite an existing output .rad
  --dry-run            print the commands without downloading or converting
  -h, --help           show this help

Anything after `--` is passed to rad-convert unchanged.

Environment: HF_TOKEN (gated repos), CALIB, RADIANCE_IMAGE, RADIANCE_CATALOG,
RADIANCE_MODELS_DIR, RADIANCE_OUT_DIR, RADIANCE_RECIPES_DIR.
EOF
}

die_usage() {
    printf '%s\n' "error: $*" >&2
    usage >&2
    exit 2
}

while (($#)); do
    case $1 in
        --list) list=1; shift ;;
        --plan) plan=1; shift ;;
        --download-only) download_only=1; shift ;;
        --no-download) no_download=1; shift ;;
        --refresh) refresh=1; shift ;;
        --source) source_override=$2; shift 2 ;;
        --draft) draft_override=$2; shift 2 ;;
        --out) out_override=$2; shift 2 ;;
        --calib) calib=$2; shift 2 ;;
        --revision) revision=$2; shift 2 ;;
        --set) extra_sets+=("$2"); shift 2 ;;
        --force) force=1; shift ;;
        --dry-run) dry_run=1; shift ;;
        -h | --help) usage; exit 0 ;;
        --)
            shift
            extra_args=("$@")
            break
            ;;
        -*) die_usage "unknown option: $1" ;;
        *)
            [[ -z $id ]] || die_usage "only one catalog id may be given"
            id=$1
            shift
            ;;
    esac
done

command -v jq >/dev/null 2>&1 || rad_die "jq is not on PATH"
[[ -f $catalog ]] || rad_die "catalog not found: $catalog"

if ((list)); then
    jq -r '.models[] | [.id, .source, (.recipes | join(",")), .output] | @tsv' "$catalog" |
        awk -F '\t' 'BEGIN {
            printf "%-34s %-46s %-38s %s\n", "ID", "SOURCE", "RECIPE", "OUTPUT"
            printf "%-34s %-46s %-38s %s\n", "--", "------", "------", "------"
        }
        { printf "%-34s %-46s %-38s %s\n", $1, $2, $3, $4 }'
    exit 0
fi

[[ -n $id ]] || die_usage "a catalog id is required (or use --list)"
[[ -n $revision ]] || revision=""

entry=$(jq -c --arg id "$id" '.models[] | select(.id == $id)' "$catalog")
[[ -n $entry ]] || {
    printf 'unknown catalog id: %s\n\n' "$id" >&2
    jq -r '.models[].id' "$catalog" | sed 's/^/  /' >&2
    exit 2
}

jget() { jq -r "$1 // empty" <<<"$entry"; }
jtrue() { [[ $(jq -r "$1 // false" <<<"$entry") == true ]]; }

source=$(jget '.source')
[[ -n $source ]] || rad_die "$id has no source in $catalog"
source_rev=${revision:-$(jget '.revision')}
source_rev=${source_rev:-main}
input_subdir=$(jget '.input_subdir')
draft=$(jget '.draft')
draft_rev=${revision:-$(jget '.draft_revision')}
draft_rev=${draft_rev:-main}
default_output=$(jget '.output')
default_output=${default_output:-$id.rad}
requires_calib=0
jtrue '.requires_calib' && requires_calib=1
add_vision=0
jtrue '.add_vision' && add_vision=1

mapfile -t recipes < <(jq -r '.recipes[]?' <<<"$entry")
# An entry with no recipes keeps the checkpoint's own encodings.
resolved_recipes=()
for recipe in "${recipes[@]}"; do
    if [[ $recipe == /* && -f $recipe ]]; then
        resolved_recipes+=("$recipe")
    elif [[ -f $RECIPES_DIR/$recipe ]]; then
        resolved_recipes+=("$RECIPES_DIR/$recipe")
    elif [[ -f $WORKSPACE_ROOT/$recipe ]]; then
        resolved_recipes+=("$WORKSPACE_ROOT/$recipe")
    else
        rad_die "recipe '$recipe' is missing; run ./scripts/sync-recipes.sh"
    fi
    if grep -q 'calib=\$CALIB' "${resolved_recipes[-1]}"; then
        requires_calib=1
    fi
done
recipes=("${resolved_recipes[@]}")

if ((requires_calib && download_only == 0)); then
    [[ -n $calib ]] ||
        rad_die "$id needs calibration data; set CALIB=DIR or pass --calib DIR"
fi
if [[ -n $calib ]]; then
    [[ -e $calib ]] || rad_die "calibration path does not exist: $calib"
    calib=$(realpath -- "$calib")
    export CALIB=$calib
    case "$calib" in
        "$WORKSPACE_ROOT" | "$WORKSPACE_ROOT"/*) ;;
        *)
            RADIANCE_EXTRA_MOUNTS="${RADIANCE_EXTRA_MOUNTS:-} $calib:$calib:ro"
            export RADIANCE_EXTRA_MOUNTS
            ;;
    esac
fi

if [[ -n $out_override ]]; then
    if [[ -d $out_override || $out_override == */ ]]; then
        mkdir -p "$out_override"
        out=$(realpath -- "$out_override")/$default_output
    else
        out=$(realpath -m -- "$out_override")
    fi
else
    mkdir -p "$OUT_DIR"
    out=$OUT_DIR/$default_output
fi

text_out=""
if ((add_vision)); then
    text_out=${out%.rad}-text.rad
    [[ $text_out == "$out" ]] && text_out=$out-text.rad
fi

print_cmd() {
    printf '+'
    printf ' %q' "$@"
    printf '\n'
}

# Make a host path outside the workspace visible to the container.
add_extra_mount() {
    local path=$1 mode=${2:-ro} parent
    [[ -n $path ]] || return 0
    if [[ -e $path ]]; then
        parent=$(realpath -- "$path")
    else
        parent=$(realpath -m -- "$(dirname -- "$path")")
    fi
    case "$parent" in
        "$WORKSPACE_ROOT" | "$WORKSPACE_ROOT"/*) return 0 ;;
    esac
    case " ${RADIANCE_EXTRA_MOUNTS:-} " in
        *" $parent:$parent"*) return 0 ;;
    esac
    RADIANCE_EXTRA_MOUNTS="${RADIANCE_EXTRA_MOUNTS:-} $parent:$parent:$mode"
    export RADIANCE_EXTRA_MOUNTS
}

download_repo() {
    local repo=$1 dir=$2 rev=$3
    if ((no_download)); then
        [[ -d $dir ]] || rad_die "checkpoint not found: $dir (downloaded with $repo@$rev)"
        printf 'using %s\n' "$dir" >&2
        return 0
    fi
    if ((refresh == 0)) && [[ -f $dir/.hfget-manifest ]]; then
        printf 'using cached %s\n' "$dir" >&2
        return 0
    fi
    if ((dry_run)); then
        print_cmd "$WORKSPACE_ROOT/scripts/download.sh" "$repo" "$dir" "$rev"
        return 0
    fi
    printf 'downloading %s@%s -> %s\n' "$repo" "$rev" "$dir" >&2
    "$WORKSPACE_ROOT/scripts/download.sh" "$repo" "$dir" "$rev"
}

if [[ -n $source_override ]]; then
    input=$source_override
elif ((no_download)); then
    input=$HF_DIR/$source
else
    input=$HF_DIR/$source
fi

if [[ -n $draft_override ]]; then
    draft_dir=$draft_override
elif [[ -n $draft ]]; then
    draft_dir=$HF_DIR/$draft
else
    draft_dir=""
fi

if [[ -z $source_override ]]; then
    download_repo "$source" "$input" "$source_rev"
fi
if [[ -n $input_subdir ]]; then
    input=$input/$input_subdir
fi
if ((dry_run == 0)); then
    [[ -d $input ]] || rad_die "source checkpoint directory not found: $input"
fi

if [[ -n $draft || -n $draft_override ]]; then
    if [[ -n $draft && -z $draft_override ]]; then
        download_repo "$draft" "$draft_dir" "$draft_rev"
    fi
    if ((dry_run == 0)); then
        [[ -d $draft_dir ]] || rad_die "draft checkpoint directory not found: $draft_dir"
    fi
fi

add_extra_mount "$input" ro
[[ -n $draft || -n $draft_override ]] && add_extra_mount "$draft_dir" ro
add_extra_mount "$out" rw

if ((download_only)); then
    printf 'downloads complete for %s\n' "$id"
    exit 0
fi

if ((plan == 0 && dry_run == 0)); then
    if ((force == 0)); then
        if [[ -e $out ]]; then
            rad_die "output already exists: $out (use --force to replace it)"
        fi
        if ((add_vision)) && [[ -e $text_out ]]; then
            rad_die "intermediate output already exists: $text_out (use --force to replace it)"
        fi
    else
        rm -f -- "$out"
        if ((add_vision)); then
            rm -f -- "$text_out"
        fi
    fi
fi

args=("$input")
if [[ -n $draft || -n $draft_override ]]; then
    args+=(--draft-model "$draft_dir")
fi

add_file_args() {
    local key=$1 kind=$2
    local rel
    while IFS= read -r rel; do
        [[ -n $rel ]] || continue
        local file
        if [[ $rel == /* ]]; then
            file=$rel
        else
            file=$input/$rel
        fi
        [[ -f $file ]] || {
            ((dry_run)) || rad_die "$kind file not found: $file"
        }
        if [[ $kind == tokenizer ]]; then
            args+=(--tokenizer "$file")
        elif [[ $kind == tokenizer2 ]]; then
            args+=(--tokenizer2 "$file")
        elif [[ $kind == chat-template ]]; then
            args+=(--chat-template "$file")
        else
            args+=(--add "$file")
        fi
    done < <(jq -r --arg key "$key" '.[$key] // empty | if type == "array" then .[] else . end' <<<"$entry")
}

add_file_args 'tokenizer' tokenizer
add_file_args 'tokenizer2' tokenizer2
add_file_args 'chat_template' chat-template
add_file_args 'add' add

for recipe in "${recipes[@]}"; do
    args+=(--recipe "$recipe")
done

while IFS= read -r key; do
    [[ -n $key ]] || continue
    value=$(jq -r --arg key "$key" '.set[$key]' <<<"$entry")
    args+=(--set "$key=$value")
done < <(jq -r '.set // {} | keys[]' <<<"$entry")

for pair in "${extra_sets[@]}"; do
    args+=(--set "$pair")
done

while IFS= read -r arg; do
    [[ -n $arg ]] && args+=("$arg")
done < <(jq -r '.args[]?' <<<"$entry")

((${#extra_args[@]})) && args+=("${extra_args[@]}")

first_out=$out
if ((add_vision)); then
    first_out=$text_out
fi
args+=(-o "$first_out")
((plan)) && args+=(--plan-only)

if ((dry_run)); then
    print_cmd "$WORKSPACE_ROOT/scripts/rad-convert.sh" "${args[@]}"
    if ((add_vision && plan == 0)); then
        print_cmd "$WORKSPACE_ROOT/scripts/rad-convert.sh" "$input" \
            --add-vision "$text_out" -o "$out"
    fi
    exit 0
fi

printf 'building %s\n  source: %s\n  recipes: %s\n  output: %s\n' \
    "$id" "$input" "${recipes[*]}" "$out" >&2
if ((plan)); then
    printf '  mode: plan only\n' >&2
fi

"$WORKSPACE_ROOT/scripts/rad-convert.sh" "${args[@]}"

if ((plan == 0 && add_vision)); then
    printf 'adding vision: %s -> %s\n' "$text_out" "$out" >&2
    "$WORKSPACE_ROOT/scripts/rad-convert.sh" "$input" \
        --add-vision "$text_out" -o "$out"
fi

if ((plan == 0)); then
    "$WORKSPACE_ROOT/scripts/rad-info.sh" "$out"
    printf 'built %s\n' "$out"
fi
