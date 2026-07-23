#!/usr/bin/env bash
# Backs up ${DATA_ROOT} to a dated tar.gz archive. Safe to re-run
# (same-day re-runs overwrite the same archive atomically).
#
# The stack is stopped for the duration of the archive step to guarantee a
# consistent snapshot (Postgres/SQLite files must not change mid-tar), then
# restarted — but only if it was actually running when we started.
#
# By default ${DATA_ROOT}/ollama/models (LLM model blobs) is EXCLUDED:
# models are re-pullable with `ollama pull` and typically weigh GBs.
# Pass --full to include them.
#
# NOTE (Linux): some service data (e.g. Postgres) is written by container
# users like uid 999, so run this script with sudo if tar reports
# "Permission denied" on ${DATA_ROOT} subdirectories.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() {
  cat <<'EOF'
Usage: scripts/backup.sh [--output-dir DIR] [--full]

Stops the Selfdom stack, archives ${DATA_ROOT} to
selfdom-backup-YYYY-MM-DD.tar.gz, restarts the stack, and prints a
ready-to-paste daily cron line.

  --output-dir DIR  Directory to write the archive to (default: repo root)
  --full            Also include Ollama model blobs (${DATA_ROOT}/ollama/models).
                    Excluded by default — models are re-pullable and large.
  -h, --help        Show this help
EOF
}

full=0
output_dir=$PWD
while [ $# -gt 0 ]; do
  case $1 in
    --output-dir)
      output_dir=${2:?--output-dir requires a value}
      shift 2
      ;;
    --output-dir=*)
      output_dir=${1#*=}
      shift
      ;;
    --full)
      full=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ ! -f .env ]; then
  echo "ERROR: .env not found. Run: cp .env.example .env  (then edit it)" >&2
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${DATA_ROOT:?DATA_ROOT is not set in .env}"
if [ ! -d "$DATA_ROOT" ]; then
  echo "ERROR: DATA_ROOT=$DATA_ROOT does not exist — nothing to back up." >&2
  exit 1
fi

mkdir -p "$output_dir"
archive="$output_dir/selfdom-backup-$(date +%F).tar.gz"
tmp_archive="$archive.partial"

# Stop the stack only if it is running, and restart it afterwards no matter
# how the archive step went (trap covers failures too). Never `down`, never
# touches data (G7).
was_running=0
if [ -n "$(docker compose ps -q)" ]; then
  was_running=1
fi

cleanup() {
  rm -f "$tmp_archive"
  if [ "$was_running" -eq 1 ]; then
    echo "Restarting stack..."
    docker compose start
  fi
}
trap cleanup EXIT

if [ "$was_running" -eq 1 ]; then
  echo "Stopping stack for a consistent snapshot..."
  docker compose stop
else
  echo "Stack is not running — backing up cold data."
fi

echo "Archiving $DATA_ROOT -> $archive ..."
if [ "$full" -eq 1 ]; then
  tar -czf "$tmp_archive" -C "$DATA_ROOT" .
else
  tar -czf "$tmp_archive" --exclude='./ollama/models' -C "$DATA_ROOT" .
fi
mv "$tmp_archive" "$archive"

archive_size=$(du -h "$archive" | cut -f1)
echo "Backup complete: $archive ($archive_size)"
if [ "$full" -eq 0 ]; then
  echo "Note: Ollama model blobs were excluded (re-pull with 'ollama pull'; use --full to include them)."
fi

cat <<EOF

Daily backup (RPO <= 24h) — paste into 'crontab -e':
30 3 * * * cd '$PWD' && ./scripts/backup.sh --output-dir '$output_dir' >> '$PWD'/backup.log 2>&1
EOF
