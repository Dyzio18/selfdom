#!/usr/bin/env bash
# Restores a backup archive produced by scripts/backup.sh into ${DATA_ROOT},
# then starts the stack. Safe to re-run.
#
# Data safety (G7): refuses to touch a non-empty ${DATA_ROOT} unless --force
# is given, and even then only extracts over it — it never deletes anything.
#
# Note: archives made without --full do not contain Ollama model blobs;
# re-pull models after restoring (e.g. `docker compose exec ollama ollama
# pull qwen2.5:0.5b`).
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() {
  cat <<'EOF'
Usage: scripts/restore.sh [--force] ARCHIVE

Extracts ARCHIVE (a selfdom-backup-*.tar.gz made by scripts/backup.sh)
into ${DATA_ROOT} and starts the stack.

  --force     Allow extracting into a non-empty ${DATA_ROOT}. Existing
              files with the same paths are overwritten; nothing is deleted.
  -h, --help  Show this help
EOF
}

force=0
archive=""
while [ $# -gt 0 ]; do
  case $1 in
    --force)
      force=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "ERROR: unknown flag: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [ -n "$archive" ]; then
        echo "ERROR: only one archive path may be given." >&2
        usage >&2
        exit 1
      fi
      archive=$1
      shift
      ;;
  esac
done

if [ -z "$archive" ]; then
  echo "ERROR: no archive path given." >&2
  usage >&2
  exit 1
fi
if [ ! -f "$archive" ]; then
  echo "ERROR: archive not found: $archive" >&2
  exit 1
fi
if ! tar -tzf "$archive" >/dev/null 2>&1; then
  echo "ERROR: $archive is not a readable .tar.gz archive." >&2
  exit 1
fi

if [ ! -f .env ]; then
  echo "ERROR: .env not found. Run: cp .env.example .env  (then edit it)" >&2
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${DATA_ROOT:?DATA_ROOT is not set in .env}"

if [ -d "$DATA_ROOT" ] && [ -n "$(ls -A "$DATA_ROOT" 2>/dev/null)" ] && [ "$force" -eq 0 ]; then
  echo "ERROR: DATA_ROOT=$DATA_ROOT is not empty — refusing to overwrite." >&2
  echo "       Re-run with --force to extract over the existing data." >&2
  exit 1
fi

echo "Stopping stack before restore..."
docker compose stop

mkdir -p "$DATA_ROOT"
echo "Restoring $archive -> $DATA_ROOT ..."
tar -xzf "$archive" -C "$DATA_ROOT"

echo "Starting stack..."
docker compose up -d

echo "Restore complete. Check service health with: docker compose ps"
