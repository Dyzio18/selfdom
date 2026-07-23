# Troubleshooting

The top failure modes people hit, and how to fix them. Every command below
was actually run against a live stack while writing this guide.

## 1. Port already in use

**Symptom:** `docker compose up -d` fails with something like
`Error response from daemon: ... port is already allocated`, or
`./scripts/preflight.sh` reports `[FAIL] Port 8080 (homepage) is already in use.`

**Fix:** find and stop whatever else is using the port, then retry.

```bash
# Linux
sudo lsof -i :8080
# macOS
lsof -i :8080
```

Selfdom's ports are fixed by design (see the port table in
[`docs/INSTALL.md`](INSTALL.md)) — there's no `.env` variable to remap them
in v0.1.0. If you have a real, permanent conflict on one of them, stop the
other service, or don't enable the profile that needs it (e.g. skip
`management` if something else already owns 9443).

## 2. Paperless crash-loops right after `docker compose up -d`

**Symptom:** `paperless` container restarts repeatedly; `docker compose
logs paperless` shows:

```
django.core.exceptions.ImproperlyConfigured: PAPERLESS_SECRET_KEY is not set or is the default 'change-me' value. A unique, secret key is required for secure operation.
```

**Cause:** `PAPERLESS_SECRET_KEY` (and in practice `PAPERLESS_DB_PASSWORD`,
`PAPERLESS_ADMIN_PASSWORD`, `SEARXNG_SECRET`) were left as the `change-me`
placeholder from `.env.example`. Paperless-ngx 3.x actively refuses to boot
with the literal placeholder value.

**Fix:** generate real secrets and update `.env`, then bring Paperless back
up:

```bash
openssl rand -hex 32   # -> PAPERLESS_SECRET_KEY
openssl rand -hex 16   # -> PAPERLESS_DB_PASSWORD
# edit .env with the real values, then:
docker compose up -d paperless
```

## 3. Permission denied / files owned by the wrong user (PUID/PGID)

**Symptom:** a service fails to write its config/database, or files created
under `DATA_ROOT`/`MEDIA_ROOT` on the host are unexpectedly owned by `root`
or some other unfamiliar UID.

**Cause:** `PUID`/`PGID` in `.env` don't match the host user that owns
`DATA_ROOT`/`MEDIA_ROOT`, or those directories were created before `.env`
was configured (e.g. by `root` via `sudo`).

**Fix:** confirm your host user's IDs and match them in `.env`, then fix
existing ownership:

```bash
id -u   # -> PUID
id -g   # -> PGID
sudo chown -R "$(id -u)":"$(id -g)" /path/to/DATA_ROOT /path/to/MEDIA_ROOT
docker compose up -d
```

On native Linux, some services (Postgres inside `paperless-db` in
particular) write as a fixed in-container UID rather than `PUID`/`PGID` —
if `tar`/backup/restore reports "Permission denied" on those subdirectories,
run the script with `sudo`.

## 4. Low RAM + Ollama: model load fails or gets OOM-killed

**Symptom:** `ollama pull`/`ollama run` hangs, fails, or the `ollama`
container restarts unexpectedly under memory pressure; `docker compose ps`
shows it flapping between `Up` and restarting.

**Cause:** the `ai` profile plus a loaded model needs meaningfully more RAM
than core mode — the BRD target is full stack **< 3.5 GB idle**, but an
actively *loaded* LLM adds on top of that, roughly the size of the model
weights (a 2 GB `llama3.2` pull needs several GB of RAM headroom once
loaded; core-only mode targets < 2 GB).

**Fix — pick one:**

- Use a smaller model, e.g. `qwen2.5:0.5b` (~400 MB, what CI/smoke-test
  uses):
  ```bash
  docker compose exec ollama ollama pull qwen2.5:0.5b
  ```
- Free RAM on the host, or add swap.
- Drop the `ai` profile entirely for a low-RAM host (core mode, < 2 GB
  idle) — set `COMPOSE_PROFILES=` in `.env`, then `docker compose up -d`.

Check current usage any time with:

```bash
docker stats --no-stream
```

## 5. Stack doesn't reach "healthy" in time / healthcheck timeouts

**Symptom:** `./scripts/smoke-test.sh` prints `Timed out waiting for: <service>`,
or `docker compose ps` shows a service stuck at `health: starting` well past
its usual boot time.

**Fix:** check that specific service's logs first — this is almost always
informative:

```bash
docker compose logs --tail 100 <service>
```

Common legitimate slow-boot causes (not bugs, just first-boot cost):

- **`open-webui`** downloads a sentence-transformers embedding model from
  Hugging Face on its very first boot — this can take a minute or more on a
  slow connection (its healthcheck `start_period` is 60s for this reason).
- **`paperless`** waits on `paperless-db`/`paperless-redis` to report
  healthy first (`depends_on: condition: service_healthy`) before it even
  starts.
- A cold host under load (e.g. right after `docker compose up -d` pulls
  several images) is simply slower than steady-state.

If a service is genuinely stuck (not just slow), `docker compose logs` will
show the real error — cross-reference it against the other entries in this
document (e.g. #2 for Paperless, #3 for permission errors).

## 6. Dropped a file into Paperless's `consume/` folder and nothing happened

**Symptom:** you copy a PDF into `DATA_ROOT/paperless/consume/` while the
stack is already running, and it never appears in Paperless's document list
— but restarting the `paperless` container makes it show up immediately.

**Cause:** Paperless watches `consume/` using inotify (Linux kernel
filesystem-change notifications) by default, which does not reliably fire
for changes made through **network or virtual filesystems** — NFS, SMB, and
notably **virtiofs** (the bind-mount mechanism Docker Desktop and Colima
use on macOS). This is a well-known upstream limitation, not a Selfdom bug,
and is not expected to occur on the plan's native-Linux/ext4 target — but
it's exactly what you'll see running Selfdom under Docker Desktop/Colima on
macOS.

**Fix:** switch Paperless to polling-based consume-dir watching by adding
`PAPERLESS_CONSUMER_POLLING_INTERVAL` (seconds) to the `paperless` service's
environment in `compose.yaml`, e.g. `PAPERLESS_CONSUMER_POLLING_INTERVAL:
"30"`, then `docker compose up -d paperless`. This isn't enabled by default
because native inotify is more efficient and correct on the plan's actual
Linux/ext4 target — only add it if your `DATA_ROOT` sits on a network or
virtual filesystem. As a one-off workaround without editing compose.yaml,
just restart the container — Paperless scans `consume/` for existing files
on startup:

```bash
docker compose restart paperless
```

## 7. Dashboard shows placeholder/broken content instead of my services

**Symptom:** `http://<your-server-ip>:8080` loads (HTTP 200), but shows an
empty or placeholder-looking page instead of your real service tiles —
even though it works fine from `localhost:8080` on the Docker host itself.

**Cause:** Homepage (v1.0+) validates the request's `Host` header against
an allowlist before serving real dashboard data. `HOMEPAGE_ALLOWED_HOSTS`
in `.env.example` only covers `localhost:8080`/`127.0.0.1:8080` by default —
any other hostname:port (like your server's LAN IP) fails that check.

**Fix:** add your server's LAN IP or hostname (with port) to
`HOMEPAGE_ALLOWED_HOSTS` in `.env`, then restart Homepage:

```ini
HOMEPAGE_ALLOWED_HOSTS=localhost:8080,127.0.0.1:8080,192.168.1.10:8080
```

```bash
docker compose up -d homepage
```

See [`docs/CONFIGURATION.md`](CONFIGURATION.md#homepages-allowed-hosts-check)
for the full explanation.

## 8. FileBrowser admin password lost

**Symptom:** you missed (or lost) the randomly-generated admin password
FileBrowser printed to its logs on first boot, and `docker compose logs
filebrowser | grep 'randomly generated'` no longer shows it (log rotated,
or the container's been recreated since).

**Fix:** reset it directly against FileBrowser's database using its CLI.
The database is locked while the server is running, so stop the container
first and use `docker compose run` against the same volume:

```bash
docker compose stop filebrowser
docker compose run --rm --entrypoint sh filebrowser \
  -c "filebrowser -d /database/filebrowser.db users update admin --password YOUR_NEW_PASSWORD"
docker compose start filebrowser
```

`YOUR_NEW_PASSWORD` must be at least 12 characters (FileBrowser enforces a
minimum length and will refuse a shorter one with `password is too short,
minimum length is 12`).

## 9. `ollama pull` fails, hangs, or times out

**Symptom:** `docker compose exec ollama ollama pull <model>` never
completes, or fails with a network/DNS error.

**Cause:** Ollama needs outbound internet access to reach its model
registry. It sits on both the `selfdom` and `selfdom-internal` networks
specifically so it *can* reach the internet (an `internal: true`-only
network blocks all external traffic by Docker design) — but it still
depends on the host actually having working internet/DNS, or being behind
a restrictive firewall/proxy that blocks Docker's outbound traffic.

**Fix:** check connectivity from inside the container and check the logs:

```bash
docker compose exec ollama sh -c "wget -qO- --timeout=5 https://ollama.com >/dev/null && echo OK || echo FAIL"
docker compose logs --tail 50 ollama
```

If your network requires a proxy, configure Docker's daemon-wide or
per-container proxy settings per Docker's own documentation — that's a host
networking concern outside Selfdom's compose file.

## 10. Portainer doesn't show up / `docker compose up -d` doesn't start it

**Symptom:** you expect Portainer at https://localhost:9443 but
`docker compose ps` doesn't list it at all.

**Cause:** Portainer is gated behind the `management` Compose profile,
which is **off by default** — this is intentional (see the docker.sock
security warning in [`docs/CONFIGURATION.md`](CONFIGURATION.md#compose-profiles)
before turning it on).

**Fix:** enable the profile in `.env` and re-apply:

```ini
COMPOSE_PROFILES=ai,management
```

```bash
docker compose up -d
```

Confirm it published only `9443` (not the edge-agent port `8000`, which
would collide with Paperless):

```bash
docker compose --profile management config | grep -A3 'container_name: selfdom-portainer'
```

## Still stuck?

- `docker compose logs <service>` — always the first move.
- `./scripts/preflight.sh` — catches most host-level setup problems before
  they turn into confusing runtime errors.
- `./scripts/smoke-test.sh` — tells you exactly which service(s) are
  failing their health/endpoint checks, not just "something's wrong."
- Open an issue with the output of the above — see
  [`CONTRIBUTING.md`](../CONTRIBUTING.md).
