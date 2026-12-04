#!/usr/bin/env bash
# Upload a converted container (or a directory) to the Hugging Face Hub.
#
#   HF_TOKEN=hf_... ./scripts/upload.sh StillDeadcode/my-model out/my-model.rad
#   HF_TOKEN=hf_... ./scripts/upload.sh my-user/my-model out/ --private
#
# The token is read from HF_TOKEN and is never written to disk or printed. The repository is
# created when it does not exist (use --no-create to require an existing one). Files are pushed
# through git-lfs, so the repository keeps large .rad files out of normal git history.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

usage() {
    cat <<'EOF'
usage: upload.sh [options] <org/repo> <file-or-directory>

  --revision REF     branch to push to (default main)
  --private          create the repository as private
  --no-create        fail instead of creating a missing repository
  --message TEXT     commit message
  --dry-run          list what would be uploaded; does not need HF_TOKEN
  -h, --help         show this help

Environment:
  HF_TOKEN           Hugging Face token with write access (required unless --dry-run)
EOF
}

repo=""
source_path=""
revision=${HF_REVISION:-main}
private=0
create=1
message=""
dry_run=0

while (($#)); do
    case $1 in
        --revision) revision=$2; shift 2 ;;
        --private) private=1; shift ;;
        --no-create) create=0; shift ;;
        --message) message=$2; shift 2 ;;
        --dry-run) dry_run=1; shift ;;
        -h | --help) usage; exit 0 ;;
        --) shift; break ;;
        -*) printf 'unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
        *)
            if [[ -z $repo ]]; then
                repo=$1
            elif [[ -z $source_path ]]; then
                source_path=$1
            else
                printf 'too many arguments\n' >&2
                usage >&2
                exit 2
            fi
            shift
            ;;
    esac
done

[[ -n $repo && -n $source_path ]] || { usage >&2; exit 2; }
[[ $repo == */* ]] || rad_die "expected a repo id such as org/name, got '$repo'"
[[ -e $source_path ]] || rad_die "source does not exist: $source_path"
[[ $revision != "" ]] || rad_die "revision must not be empty"

list_files() {
    if [[ -d $source_path ]]; then
        (cd -- "$source_path" && find . -type f ! -path './.git/*' -printf '%P\n' | LC_ALL=C sort)
    else
        basename -- "$source_path"
    fi
}

file_count=$(list_files | wc -l)
((file_count > 0)) || rad_die "source contains no files: $source_path"

if ((dry_run)); then
    printf 'repo:     %s\n' "$repo"
    printf 'revision: %s\n' "$revision"
    printf 'private:  %s\n' "$([[ $private == 1 ]] && echo yes || echo no)"
    printf 'create:   %s\n' "$([[ $create == 1 ]] && echo yes || echo no)"
    printf 'source:   %s (%d file(s))\n' "$source_path" "$file_count"
    list_files | sed 's/^/  /'
    exit 0
fi

[[ -n ${HF_TOKEN:-} ]] || rad_die "HF_TOKEN is not set; export a token with write access"
command -v git >/dev/null 2>&1 || rad_die "git is not on PATH"
command -v git-lfs >/dev/null 2>&1 || rad_die "git-lfs is not on PATH (enter nix-shell)"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/radiance-upload.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

askpass=$tmp/askpass.sh
cat >"$askpass" <<'EOF'
#!/bin/sh
case "$1" in
    *sername*) printf '%s\n' user ;;
    *) printf '%s\n' "$HF_TOKEN" ;;
esac
EOF
chmod 700 "$askpass"
export GIT_ASKPASS=$askpass
export GIT_TERMINAL_PROMPT=0
export GIT_LFS_SKIP_SMUDGE=1

api="https://huggingface.co/api/models/$repo"
status=$(curl -sS -o "$tmp/repo.json" -w '%{http_code}' \
    -H "Authorization: Bearer $HF_TOKEN" "$api" || true)

case $status in
    200) exists=1 ;;
    404)
        exists=0
        if ((create == 0)); then
            rad_die "repository $repo does not exist and --no-create was given"
        fi
        ;;
    401 | 403) rad_die "HF_TOKEN was rejected ($status); check its write scope" ;;
    *) rad_die "could not query $repo (HTTP $status)" ;;
esac

clone_dir=$tmp/repo
if ((exists)); then
    printf 'cloning %s ...\n' "$repo" >&2
    git clone --depth 1 "https://huggingface.co/$repo" "$clone_dir"
else
    printf 'creating %s ...\n' "$repo" >&2
    org=${repo%%/*}
    name=${repo#*/}
    me=$(curl -fsS -H "Authorization: Bearer $HF_TOKEN" \
        "https://huggingface.co/api/whoami-v2" | jq -r '.name // empty')
    if [[ -n $me && $org == "$me" ]]; then
        payload=$(jq -n --arg name "$name" --argjson private "$([[ $private == 1 ]] && echo true || echo false)" \
            '{name: $name, type: "model", private: $private}')
    else
        payload=$(jq -n --arg name "$name" --arg org "$org" --argjson private "$([[ $private == 1 ]] && echo true || echo false)" \
            '{name: $name, type: "model", organization: $org, private: $private}')
    fi
    curl -fsS -X POST "https://huggingface.co/api/repos/create" \
        -H "Authorization: Bearer $HF_TOKEN" \
        -H "Content-Type: application/json" \
        -d "$payload" >/dev/null
    mkdir -p "$clone_dir"
    git -C "$clone_dir" init -q -b main
    git -C "$clone_dir" remote add origin "https://huggingface.co/$repo"
fi

if [[ -d $source_path ]]; then
    tar -C "$source_path" --exclude=.git -cf - . | tar -C "$clone_dir" -xf -
else
    cp -- "$source_path" "$clone_dir/$(basename -- "$source_path")"
fi

git -C "$clone_dir" lfs install --local >/dev/null
if command -v hf >/dev/null 2>&1; then
    hf lfs-enable-largefiles "$clone_dir" >&2
fi
while IFS= read -r rel; do
    git -C "$clone_dir" lfs track --filename "$rel" >/dev/null
done < <(list_files)

git -C "$clone_dir" add --all
if git -C "$clone_dir" diff --cached --quiet; then
    printf 'nothing changed in %s\n' "$repo"
    exit 0
fi

if [[ -z $message ]]; then
    message="Upload $(basename -- "$source_path")"
fi
user_name=$(git config user.name || true)
user_email=$(git config user.email || true)
[[ -n $user_name ]] || user_name="radiance-model-build"
[[ -n $user_email ]] || user_email="radiance-model-build@localhost"
git -C "$clone_dir" \
    -c user.name="$user_name" \
    -c user.email="$user_email" \
    commit -q -m "$message"

printf 'pushing %d file(s) to %s@%s ...\n' "$file_count" "$repo" "$revision" >&2
# A freshly created repository can carry an initial commit the local clone
# does not know about, so rebase ours onto the remote before pushing.
git -C "$clone_dir" fetch origin "$revision" 2>/dev/null || true
git -C "$clone_dir" rebase "origin/$revision" --autostash 2>&1 >&2 || true
git -C "$clone_dir" push origin "HEAD:$revision"
printf 'uploaded https://huggingface.co/%s/tree/%s\n' "$repo" "$revision"
