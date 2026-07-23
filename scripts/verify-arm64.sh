#!/usr/bin/env bash
# Verifies every image pinned in compose.yaml publishes both amd64 and
# arm64 manifests (v0.1.0 supports both architectures). Safe to re-run.
# Requires network access to the registries; no images are pulled.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail=0
count=0

images=$(grep -E '^[[:space:]]*image:' compose.yaml | awk '{print $2}')

for img in $images; do
  count=$((count + 1))
  manifest=$(docker manifest inspect "$img" 2>/dev/null) || {
    echo "[FAIL] $img — docker manifest inspect failed (bad tag or registry unreachable)"
    fail=1
    continue
  }
  missing=""
  for arch in amd64 arm64; do
    if ! grep -q "\"architecture\": *\"$arch\"" <<<"$manifest"; then
      missing="$missing $arch"
    fi
  done
  if [ -z "$missing" ]; then
    echo "[ OK ] $img — amd64 + arm64 published"
  else
    echo "[FAIL] $img — missing manifest(s):$missing"
    fail=1
  fi
done

echo
if [ "$fail" -ne 0 ]; then
  echo "arm64 verification FAILED — see [FAIL] lines above."
  exit 1
fi
echo "All $count pinned images publish amd64 + arm64."
