# Installing Selfdom

This guide takes you from a fresh machine to a fully running Selfdom stack.
Every command below was run against a live stack while writing this guide —
copy-paste them as-is.

## 1. Prerequisites

- **Docker Engine ≥ 24** with the **Compose v2** plugin (`docker compose version` must work — not the old standalone `docker-compose`).
- **8 GB RAM** minimum (16 GB+ recommended if you plan to run local AI models via the `ai` profile — enabled by default).
- **x86-64 or ARM64** host (e.g. a home server, NUC, or Raspberry Pi 5).
- Some free disk space for your media library and service data.
- `openssl` on your `PATH` (used below to generate real secrets — it ships with virtually every Linux distro and macOS).

Run `./scripts/preflight.sh` at any point after cloning to have these checked automatically (see step 4).

## 2. Clone the repository

```bash
git clone https://github.com/Dyzio18/selfdom.git
cd selfdom
```

## 3. Configure `.env`

Copy the example file:

```bash
cp .env.example .env
```

Open `.env` in an editor and set at minimum:

- `DATA_ROOT` — absolute path where service config/databases will live (e.g. `/srv/selfdom`).
- `MEDIA_ROOT` — absolute path to your media library (e.g. `/srv/media`); it should contain (or will grow) `movies/`, `tv/`, and `music/` subfolders.
- `TZ` — your timezone, e.g. `Europe/Warsaw`.
- `PUID` / `PGID` — match your host user (`id -u` / `id -g`) so files written by containers are owned by you, not root.

**Generate real secrets — do not leave the `change-me` placeholders in place.**
Paperless-ngx 3.x refuses to start if `PAPERLESS_SECRET_KEY` is left as the
literal string `change-me` (it exits with `django.core.exceptions.
ImproperlyConfigured: PAPERLESS_SECRET_KEY is not set or is the default
'change-me' value`) — this is a hard requirement, not a suggestion. Generate
and paste a real value for each of the three secrets:

```bash
# Print three real secrets, then paste each into the matching .env line
openssl rand -hex 32   # -> PAPERLESS_SECRET_KEY
openssl rand -hex 16   # -> PAPERLESS_DB_PASSWORD
openssl rand -hex 32   # -> SEARXNG_SECRET
```

Also set a real `PAPERLESS_ADMIN_PASSWORD` (used to auto-create the Paperless
admin account on first boot — see the credentials table in step 6).

If you want other devices on your LAN to load the dashboard (not just the
Docker host itself), add their address to `HOMEPAGE_ALLOWED_HOSTS`, e.g.
`HOMEPAGE_ALLOWED_HOSTS=localhost:8080,127.0.0.1:8080,192.168.1.10:8080`. See
[`docs/CONFIGURATION.md`](CONFIGURATION.md) for why this variable exists.

Every `.env` variable is documented in full in
[`docs/CONFIGURATION.md`](CONFIGURATION.md).

## 4. Run the preflight check (recommended)

```bash
./scripts/preflight.sh
```

This verifies Docker's version, that Compose v2 is present, free RAM, that
`.env` exists, that `DATA_ROOT`/`MEDIA_ROOT` are writable, and that every
port your active `COMPOSE_PROFILES` needs is free. It exits `1` with a clear
`[FAIL]` message if anything needs fixing, or `0` with `Preflight OK — ready
for docker compose up.` when the host is ready.

## 5. Start the stack

```bash
docker compose up -d
```

By default `COMPOSE_PROFILES=ai` in `.env`, so this one command brings up
the full advertised stack — files, media, documents, search, dashboard,
**and** local AI (Ollama + Open WebUI). See
[`docs/CONFIGURATION.md`](CONFIGURATION.md) for **core mode** (no AI,
< 2 GB RAM) and the optional `management` profile (Portainer).

Give it a minute, then confirm everything is healthy:

```bash
docker compose ps
```

Every service should show `Up ... (healthy)`. For an automated pass/fail
report of every endpoint plus idle RAM usage, run:

```bash
./scripts/smoke-test.sh
```

(On first run this also pulls a small reference model into Ollama unless you
set `SMOKE_SKIP_MODEL=1`.)

## 6. First login per service

| Service | URL | First-login / credentials |
|---|---|---|
| Dashboard (Homepage) | http://localhost:8080 | No login — static dashboard |
| FileBrowser | http://localhost:8081 | Username `admin`, password **randomly generated on first boot** — retrieve it with:<br>`docker compose logs filebrowser \| grep 'randomly generated'` |
| Jellyfin | http://localhost:8096 | First visit runs Jellyfin's normal in-browser setup wizard (no pre-seeded account) |
| Navidrome | http://localhost:4533 | First visit prompts you to create the initial admin account in-browser |
| Paperless-ngx | http://localhost:8000 | Auto-created from `.env`: username `PAPERLESS_ADMIN_USER`, password `PAPERLESS_ADMIN_PASSWORD` |
| SearXNG | http://localhost:8888 | No login — metasearch has no accounts |
| Open WebUI (profile `ai`, default on) | http://localhost:3000 | No pre-seeded account — the **first signup becomes the admin account** |
| Portainer (profile `management`, opt-in) | https://localhost:9443 | First visit prompts you to create the initial admin account in-browser, within a short timeout window — see [`docs/CONFIGURATION.md`](CONFIGURATION.md) for the docker.sock security warning before enabling this profile |

FileBrowser's random password is printed once, to the container's logs, on
first boot. If you lose it later, see the "FileBrowser admin password lost"
entry in [`docs/TROUBLESHOOTING.md`](TROUBLESHOOTING.md) for how to reset it.

## 7. Pull your first AI model

The `ai` profile is on by default, so Ollama is already running. Pull a
model into it:

```bash
docker compose exec ollama ollama pull llama3.2
```

This downloads a ~2 GB model (a couple of minutes on a normal connection).
If your host is RAM-constrained, pull a much smaller model instead, e.g.
`qwen2.5:0.5b` (~400 MB — this is also what the CI smoke test uses).

Once the pull finishes, open Open WebUI at http://localhost:3000, sign up
(the first account becomes admin), pick your model, and chat — the request
never leaves your machine.

## 8. Add your media

Drop files into the matching subfolder of `MEDIA_ROOT` on the host:

- `MEDIA_ROOT/movies/` and `MEDIA_ROOT/tv/` — scanned by Jellyfin
- `MEDIA_ROOT/music/` — scanned by Navidrome (`ND_SCANSCHEDULE=1h`; trigger an immediate scan from Navidrome's UI if you don't want to wait)

For documents, drop a PDF (or image) into `DATA_ROOT/paperless/consume/` —
Paperless picks it up, OCRs it, and it appears via the web UI / API within a
couple of minutes. If you're running `DATA_ROOT` on a network or
virtual filesystem (NFS, SMB, or Docker Desktop/Colima's virtiofs on macOS)
and dropped files don't get picked up, see the consume-dir entry in
[`docs/TROUBLESHOOTING.md`](TROUBLESHOOTING.md).

## Next steps

- [`docs/CONFIGURATION.md`](CONFIGURATION.md) — every `.env` variable, compose profiles, telemetry switches, optional GPU/hardware-acceleration.
- [`docs/BACKUP.md`](BACKUP.md) — back up, restore, and migrate to a new host.
- [`docs/TROUBLESHOOTING.md`](TROUBLESHOOTING.md) — common failure modes and fixes.
