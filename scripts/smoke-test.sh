#!/usr/bin/env bash
# Smoke test: waits for every active-profile service to become healthy,
# then hits each service's §3 verification endpoint. Prints a per-service
# PASS/FAIL table plus total idle RAM (BRD KPI info line). Exits 0 only if
# every active-profile check passes. Safe to re-run.
#
# Environment knobs:
#   SMOKE_TIMEOUT      seconds to wait for healthchecks (default 300)
#   SMOKE_SKIP_MODEL=1 skip the Ollama model-availability check (no model
#                      pull) — used in CI where runners are small/slow.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

timeout=${SMOKE_TIMEOUT:-300}
skip_model=${SMOKE_SKIP_MODEL:-0}

# --- resolve active profiles (shell env wins over .env, like compose) -------
env_profiles_set=${COMPOSE_PROFILES+x}
env_profiles=${COMPOSE_PROFILES:-}
if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi
if [ -n "$env_profiles_set" ]; then
  COMPOSE_PROFILES=$env_profiles
fi
export COMPOSE_PROFILES=${COMPOSE_PROFILES:-}

profile_active() {
  case ",${COMPOSE_PROFILES}," in
    *,"$1",*) return 0 ;;
    *) return 1 ;;
  esac
}

# Services expected for the active profiles (compose resolves this for us).
services=$(docker compose config --services | sort)
echo "Active profiles: '${COMPOSE_PROFILES}' — expecting services:"
# shellcheck disable=SC2086
echo " " $services
echo

# --- wait for healthchecks (timeout ${timeout}s) ----------------------------
svc_health() {
  # Prints "<state> <health>" for a service's container, or "absent -".
  local out
  out=$(docker compose ps -a --format '{{.State}} {{.Health}}' "$1" 2>/dev/null | head -n1)
  if [ -z "$out" ]; then
    echo "absent -"
  else
    echo "$out"
  fi
}

echo "Waiting up to ${timeout}s for all healthchecks..."
deadline=$((SECONDS + timeout))
while :; do
  not_ready=""
  for svc in $services; do
    read -r state health <<<"$(svc_health "$svc")"
    if [ "$state" != "running" ] || [ "$health" != "healthy" ]; then
      not_ready="$not_ready $svc"
    fi
  done
  if [ -z "$not_ready" ]; then
    echo "All services healthy."
    break
  fi
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "Timed out waiting for:$not_ready"
    break
  fi
  sleep 5
done
echo

# --- per-service endpoint checks -------------------------------------------
fail_count=0
failed_services=""
table=$(printf '%-16s %-6s %s' "SERVICE" "RESULT" "DETAIL")

record() { # name PASS|FAIL|SKIP detail
  table="$table
$(printf '%-16s %-6s %s' "$1" "$2" "$3")"
  if [ "$2" = "FAIL" ]; then
    fail_count=$((fail_count + 1))
    failed_services="$failed_services $1"
  fi
}

http_check() { # name url [extra curl args...]
  local name=$1 url=$2
  shift 2
  read -r state health <<<"$(svc_health "$name")"
  if [ "$state" != "running" ] || [ "$health" != "healthy" ]; then
    record "$name" FAIL "container ${state}/${health} (not running+healthy)"
    return
  fi
  if curl -fsS -o /dev/null --max-time 10 "$@" "$url"; then
    record "$name" PASS "$url"
  else
    record "$name" FAIL "curl failed: $url"
  fi
}

internal_health_check() { # name (no published endpoint — healthcheck only)
  local name=$1
  read -r state health <<<"$(svc_health "$name")"
  if [ "$state" = "running" ] && [ "$health" = "healthy" ]; then
    record "$name" PASS "internal healthcheck"
  else
    record "$name" FAIL "container ${state}/${health} (not running+healthy)"
  fi
}

http_check filebrowser "http://localhost:8081/health"
http_check jellyfin    "http://localhost:8096/health"
http_check navidrome   "http://localhost:4533/ping"
http_check paperless   "http://localhost:8000"
http_check searxng     "http://localhost:8888/search?q=test&format=json"
http_check homepage    "http://localhost:8080"
internal_health_check paperless-db
internal_health_check paperless-redis

if profile_active ai; then
  http_check open-webui "http://localhost:3000/health"
  read -r state health <<<"$(svc_health ollama)"
  if [ "$state" != "running" ] || [ "$health" != "healthy" ]; then
    record ollama FAIL "container ${state}/${health} (not running+healthy)"
  elif [ "$skip_model" = "1" ]; then
    if docker compose exec -T ollama ollama list >/dev/null 2>&1; then
      record ollama PASS "ollama list OK (model check skipped, SMOKE_SKIP_MODEL=1)"
    else
      record ollama FAIL "ollama list failed"
    fi
  else
    # Full path: API must answer and at least one model must be available
    # (pull the small reference model if none is present yet).
    if ! docker compose exec -T ollama ollama list >/dev/null 2>&1; then
      record ollama FAIL "ollama list failed"
    else
      models=$(docker compose exec -T ollama ollama list | tail -n +2 | wc -l | tr -d ' ')
      if [ "$models" -eq 0 ]; then
        echo "No Ollama model present — pulling qwen2.5:0.5b (SMOKE_SKIP_MODEL=1 skips this)..."
        if docker compose exec -T ollama ollama pull qwen2.5:0.5b >/dev/null 2>&1; then
          record ollama PASS "pulled qwen2.5:0.5b"
        else
          record ollama FAIL "ollama pull qwen2.5:0.5b failed"
        fi
      else
        record ollama PASS "$models model(s) available"
      fi
    fi
  fi
else
  record ollama SKIP "profile 'ai' inactive"
  record open-webui SKIP "profile 'ai' inactive"
fi

if profile_active management; then
  http_check portainer "https://localhost:9443" -k
else
  record portainer SKIP "profile 'management' inactive"
fi

# --- RAM info line (BRD KPI) ------------------------------------------------
total_ram=$(docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' \
  | awk '/^selfdom-/ {
      v = $2
      unit = v; gsub(/^[0-9.]+/, "", unit)
      gsub(/[^0-9.]/, "", v)
      if (unit ~ /^GiB/)      mib = v * 1024
      else if (unit ~ /^MiB/) mib = v
      else if (unit ~ /^KiB/) mib = v / 1024
      else                    mib = v / 1024 / 1024
      sum += mib
    }
    END { printf "%.0f", sum }')

echo
echo "$table"
echo
echo "INFO: total container RAM (docker stats --no-stream): ${total_ram:-?} MiB"
echo

if [ "$fail_count" -gt 0 ]; then
  echo "SMOKE TEST FAILED — ${fail_count} check(s) failed:${failed_services}"
  exit 1
fi
echo "SMOKE TEST PASSED — all active-profile checks green."
