#!/usr/bin/env bash
# Copy a converted .rad container to the machine that serves it.
#
#   ./scripts/push-model.sh out/inkling-2-mini-iq4r-v4.rad
#   ./scripts/push-model.sh --host user@host --dest /var/lib/radiance-models out/model.rad
#
# The remote directory must exist and be writable by the SSH user. Use --sudo when the
# destination is owned by root and the account can run sudo without a password prompt.
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

host=${RADIANCE_RSYNC_HOST:-}
dest=${RADIANCE_RSYNC_DEST:-/var/lib/radiance-models}
dry_run=0
sudo=0
sources=()

usage() {
    cat <<'EOF'
usage: push-model.sh [options] <file.rad> [more files...]

  --host USER@HOST   SSH destination (or set RADIANCE_RSYNC_HOST)
  --dest DIR         remote directory (default /var/lib/radiance-models)
  --sudo             create the directory and run rsync through sudo on the remote host;
                     uploaded files are written as root:root
  --dry-run          show what rsync would transfer
  -h, --help         show this help

Environment:
  RADIANCE_RSYNC_HOST, RADIANCE_RSYNC_DEST
  RADIANCE_SSH_OPTIONS  extra options passed to ssh, for example "-p 2222"
EOF
}

while (($#)); do
    case $1 in
        --host) host=$2; shift 2 ;;
        --dest) dest=$2; shift 2 ;;
        --sudo) sudo=1; shift ;;
        --dry-run) dry_run=1; shift ;;
        -h | --help) usage; exit 0 ;;
        --) shift; sources+=("$@"); break ;;
        -*) rad_die "unknown option: $1" ;;
        *) sources+=("$1"); shift ;;
    esac
done

((${#sources[@]})) || { usage >&2; exit 2; }
[[ -n $host ]] || rad_die "set RADIANCE_RSYNC_HOST or pass --host USER@HOST"
[[ $host == *@* ]] || rad_die "expected USER@HOST, got '$host'"
[[ $dest == /* ]] || rad_die "remote destination must be absolute, got '$dest'"
command -v rsync >/dev/null 2>&1 || rad_die "rsync is not on PATH (enter nix-shell)"
command -v ssh >/dev/null 2>&1 || rad_die "ssh is not on PATH (enter nix-shell)"

for src in "${sources[@]}"; do
    [[ -f $src ]] || rad_die "not a regular file: $src"
done

remote="${host}:${dest%/}/"
rsync_path=""
ssh_args=()
if [[ -n ${RADIANCE_SSH_OPTIONS:-} ]]; then
    read -r -a ssh_args <<<"$RADIANCE_SSH_OPTIONS"
fi
if ((sudo)); then
    rsync_path="sudo rsync"
    if ((dry_run == 0)); then
        # shellcheck disable=SC2029
        ssh "${ssh_args[@]}" "$host" "sudo mkdir -p -- '$dest'"
    fi
fi

args=(-avP --partial --human-readable)
((dry_run)) && args+=(--dry-run)
[[ -n $rsync_path ]] && args+=(--rsync-path="$rsync_path")
if ((sudo)); then
    args+=(--chown=root:root)
fi
if ((${#ssh_args[@]})); then
    args+=(-e "ssh ${RADIANCE_SSH_OPTIONS}")
fi
exec rsync "${args[@]}" "${sources[@]}" "$remote"
