#!/usr/bin/env bash
# Checks the host is ready for `docker compose up`. Safe to re-run.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail=0

ok()   { printf '[ OK ] %s\n' "$1"; }
warn() { printf '[WARN] %s\n' "$1"; }
err()  { printf '[FAIL] %s\n' "$1"; fail=1; }

# --- Docker >= 24 -----------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  err "docker is not installed. See https://docs.docker.com/engine/install/"
else
  docker_version=$(docker --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1)
  docker_major=${docker_version%%.*}
  if [ -z "$docker_major" ] || [ "$docker_major" -lt 24 ]; then
    err "Docker ${docker_version:-unknown} found; Selfdom requires Docker >= 24."
  else
    ok "Docker ${docker_version} (>= 24)"
  fi
fi

# --- Compose v2 ---------------------------------------------------------
if ! docker compose version >/dev/null 2>&1; then
  err "Docker Compose v2 plugin not found. Install the 'compose' CLI plugin."
else
  ok "$(docker compose version --short 2>/dev/null | sed 's/^/Compose v/')"
fi

# --- Free RAM -------------------------------------------------------------
free_mib=0
if command -v free >/dev/null 2>&1; then
  free_mib=$(free -m | awk '/^Mem:/{print $7}')
elif command -v vm_stat >/dev/null 2>&1; then
  # macOS: "available" ~= free + inactive + speculative (all reclaimable
  # without swapping), matching what Activity Monitor reports — raw
  # "Pages free" alone drastically undercounts usable memory.
  page_size=$(vm_stat | awk -F'(' '/page size/{gsub(/[^0-9]/,"",$2); print $2}')
  reclaimable_pages=$(vm_stat | awk '/^Pages (free|inactive|speculative):/{gsub(/\./,"",$NF); sum+=$NF} END{print sum+0}')
  if [ -n "$page_size" ] && [ "$reclaimable_pages" -gt 0 ]; then
    free_mib=$(( reclaimable_pages * page_size / 1024 / 1024 ))
  fi
fi

if [ "$free_mib" -gt 0 ]; then
  if [ "$free_mib" -lt 2048 ]; then
    err "Only ${free_mib} MiB free RAM; Selfdom needs at least 2 GB free."
  elif [ "$free_mib" -lt 8192 ]; then
    warn "${free_mib} MiB free RAM; 8 GB+ recommended, 16 GB+ for local AI models."
  else
    ok "${free_mib} MiB free RAM"
  fi
else
  warn "Could not determine free RAM on this platform; skipping check."
fi

# --- .env exists ----------------------------------------------------------
if [ ! -f .env ]; then
  err ".env not found. Run: cp .env.example .env  (then edit it)"
else
  ok ".env exists"
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

# --- DATA_ROOT / MEDIA_ROOT writable ---------------------------------------
check_writable_root() {
  local name=$1 path=${2:-}
  if [ -z "$path" ]; then
    err "${name} is not set in .env"
    return
  fi
  if mkdir -p "$path" 2>/dev/null && [ -w "$path" ]; then
    ok "${name}=${path} is writable"
  else
    err "${name}=${path} is not writable (create it or fix permissions)"
  fi
}

if [ -f .env ]; then
  check_writable_root DATA_ROOT "${DATA_ROOT:-}"
  check_writable_root MEDIA_ROOT "${MEDIA_ROOT:-}"
fi

# --- Ports from plan §3 free -----------------------------------------------
port_in_use() {
  local port=$1
  (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null && { exec 3<&- 3>&-; return 0; }
  return 1
}

# Always-on ports (default docker compose, no profile guard).
core_ports="8080:homepage 8081:filebrowser 8096:jellyfin 4533:navidrome 8000:paperless 8888:searxng"
profiles=${COMPOSE_PROFILES:-}

ports_to_check="$core_ports"
case ",$profiles," in
  *,ai,*) ports_to_check="$ports_to_check 3000:open-webui" ;;
esac
case ",$profiles," in
  *,management,*) ports_to_check="$ports_to_check 9443:portainer" ;;
esac

for entry in $ports_to_check; do
  port=${entry%%:*}
  svc=${entry##*:}
  if port_in_use "$port"; then
    err "Port ${port} (${svc}) is already in use."
  else
    ok "Port ${port} (${svc}) is free"
  fi
done

# --- Result -----------------------------------------------------------------
if [ "$fail" -ne 0 ]; then
  echo "Preflight FAILED — fix the [FAIL] items above before running docker compose up." >&2
  exit 1
fi

echo "Preflight OK — ready for docker compose up."
