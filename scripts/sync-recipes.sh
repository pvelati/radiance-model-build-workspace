#!/usr/bin/env bash
# sync-recipes.sh -- copy the recipes from the upstream Radiance git repo.
#
#   ./scripts/sync-recipes.sh                 # follow the repo's default branch (main/master)
#   ./scripts/sync-recipes.sh --ref main      # follow a named branch
#   ./scripts/sync-recipes.sh --check         # fail if the local copy is stale
#
# The upstream project's recipes change with the code, so this uses the branch the repository
# points HEAD at instead of a release tag. Only data/recipes is fetched; the checkout in
# ./radiance is neither modified nor required.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

repo=${RADIANCE_REPO:-https://codeberg.org/StillDeadcode/radiance.git}
ref=${RADIANCE_REF:-}
dest=${RADIANCE_RECIPES_DIR:-$WORKSPACE_ROOT/recipes}
cache=${RADIANCE_RECIPE_CACHE:-$WORKSPACE_ROOT/.cache/radiance-recipes.git}
check=0

usage() {
    cat <<'EOF'
usage: sync-recipes.sh [options]

  --repo URL    git repository (default https://codeberg.org/StillDeadcode/radiance.git)
  --ref REF     branch, tag, or commit; default is the repository's HEAD
                ("latest" and "HEAD" are accepted as aliases for the default branch)
  --dest DIR    destination directory (default ./recipes)
  --check       compare without writing; exit 1 if the local copy differs
  -h, --help    show this help

Environment: RADIANCE_REPO, RADIANCE_REF, RADIANCE_RECIPES_DIR, RADIANCE_RECIPE_CACHE
EOF
}

while (($#)); do
    case $1 in
        --repo) repo=$2; shift 2 ;;
        --ref) ref=$2; shift 2 ;;
        --dest) dest=$2; shift 2 ;;
        --check) check=1; shift ;;
        -h | --help) usage; exit 0 ;;
        *) rad_die "unknown argument: $1 (try --help)" ;;
    esac
done

case $ref in
    "" | latest | HEAD) ref=HEAD ;;
esac

command -v git >/dev/null 2>&1 || rad_die "git is not on PATH"
command -v tar >/dev/null 2>&1 || rad_die "tar is not on PATH"

# A bare cache keeps the recipe sync independent of ./radiance and avoids downloading the full
# history on every run. Fetching is shallow; only the tree that contains data/recipes arrives.
if [[ ! -d $cache ]]; then
    mkdir -p "$(dirname -- "$cache")"
    git init --bare --quiet "$cache"
fi
if git -C "$cache" remote get-url origin >/dev/null 2>&1; then
    git -C "$cache" remote set-url origin "$repo"
else
    git -C "$cache" remote add origin "$repo"
fi

printf 'fetching %s %s ...\n' "$repo" "$ref" >&2
if ! git -C "$cache" fetch --quiet --depth 1 --force origin "$ref"; then
    if [[ $ref == HEAD ]]; then
        rad_die "could not fetch the default branch of $repo"
    fi
    rad_die "could not fetch '$ref' from $repo"
fi
commit=$(git -C "$cache" rev-parse --verify 'FETCH_HEAD^{commit}')
short=${commit:0:12}

stage=$(mktemp -d "${TMPDIR:-/tmp}/radiance-recipes.XXXXXX")
cleanup() { rm -rf -- "$stage"; }
trap cleanup EXIT

git -C "$cache" archive --format=tar "$commit" data/recipes | tar -x -C "$stage"
[[ -d $stage/data/recipes ]] ||
    rad_die "commit $short does not contain data/recipes"

if ((check)); then
    if [[ ! -d $dest ]]; then
        printf 'recipes are not synced: %s does not exist\n' "$dest" >&2
        exit 1
    fi
    if diff -qr --exclude=.git "$stage/data/recipes" "$dest" >/dev/null; then
        printf 'recipes are up to date with %s (%s)\n' "$ref" "$short"
        exit 0
    fi
    diff -qr --exclude=.git "$stage/data/recipes" "$dest" >&2 || true
    printf 'recipes differ from %s (%s); run ./scripts/sync-recipes.sh\n' "$ref" "$short" >&2
    exit 1
fi

mkdir -p "$(dirname -- "$dest")"
old="$dest.old.$$"
if [[ -e $dest ]]; then
    mv -- "$dest" "$old"
fi
if mv -- "$stage/data/recipes" "$dest"; then
    rm -rf -- "$old"
else
    [[ -e $old ]] && mv -- "$old" "$dest"
    rad_die "could not install recipes into $dest"
fi

printf 'synced %s recipes from %s (%s) into %s\n' \
    "$(find "$dest" -maxdepth 1 -type f -name '*.recipe' | wc -l)" "$ref" "$short" "$dest"
