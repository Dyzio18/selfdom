# Configuring Selfdom

All configuration lives in a single `.env` file at the repo root, plus a
handful of static config files under `config/` that ship with the repo
(SearXNG, Homepage). This document covers every `.env` variable, the
Compose profile system, telemetry switches, and optional hardware
acceleration.

## `.env` variable reference

Copy `.env.example` to `.env` (`cp .env.example .env`) and edit it. Every
variable Selfdom reads is listed below; nothing else is needed.

| Variable | Default (in `.env.example`) | Purpose |
|---|---|---|
| `DATA_ROOT` | `/srv/selfdom` | Bind-mount root for all persistent service state (config, databases, consume dir, model store). Must be an absolute path, writable by `PUID`/`PGID`. |
| `MEDIA_ROOT` | `/srv/media` | Bind-mount root for your media library. Expects `movies/`, `tv/`, `music/` subfolders (Jellyfin/Navidrome mount these read-only). |
| `TZ` | `Etc/UTC` | Timezone applied to every container (e.g. `Europe/Warsaw`), so logs and scheduled scans use local time. |
| `PUID` | `1000` | Host UID that container processes run/write as. Match your host user (`id -u`) so bind-mounted files aren't owned by root. |
| `PGID` | `1000` | Host GID, same reasoning as `PUID` (`id -g`). |
| `COMPOSE_PROFILES` | `ai` | Which optional Compose profiles are active. See [Compose profiles](#compose-profiles) below. |
| `PAPERLESS_SECRET_KEY` | `change-me` (**must be replaced**) | Django secret key for Paperless-ngx. Paperless-ngx 3.x refuses to boot with the literal placeholder — generate a real value with `openssl rand -hex 32`. |
| `PAPERLESS_DB_PASSWORD` | `change-me` (**must be replaced**) | Password for the internal Paperless Postgres user. Generate with `openssl rand -hex 16` (or similar). |
| `PAPERLESS_ADMIN_USER` | `admin` | Username for the Paperless admin account, auto-created on first boot. |
| `PAPERLESS_ADMIN_PASSWORD` | `change-me` (**must be replaced**) | Password for that auto-created admin account — set a real value before first boot; it's only applied at initial account creation. |
| `PAPERLESS_OCR_LANGUAGE` | `eng` | Tesseract OCR language code used when ingesting documents, e.g. `eng`, `deu`, `fra`, `pol`. See [OCR languages](#ocr-languages) below. |
| `SEARXNG_SECRET` | `change-me` (**must be replaced**) | SearXNG's session secret. Generate with `openssl rand -hex 32`. Note: the placeholder text stays visible in `config/searxng/settings.yml` on disk even after you set this — SearXNG overrides it from the environment variable at startup and never rewrites the file; this is upstream's documented, intentional behavior, not a wiring bug. |
| `HOMEPAGE_ALLOWED_HOSTS` | `localhost:8080,127.0.0.1:8080` | Comma-separated list of `host:port` values the Homepage dashboard will accept requests for. See [Homepage's allowed-hosts check](#homepages-allowed-hosts-check) below — **you must add your server's LAN address here** to load the dashboard from any device other than the Docker host itself. |

Only the three Paperless/SearXNG secrets and the admin password ship as
`change-me` placeholders — those are the actual secrets (G3: zero secrets in
git). Everything else ships with a safe, usable default.

## Compose profiles

Selfdom uses [Compose profiles](https://docs.docker.com/compose/how-tos/profiles/)
to make the AI stack optional without needing a second compose file.
`COMPOSE_PROFILES` in `.env` controls which profiles are active for every
`docker compose` command run in this directory.

| Profile | Services | Default | Enable |
|---|---|---|---|
| *(none / core)* | filebrowser, jellyfin, navidrome, paperless, paperless-db, paperless-redis, searxng, homepage | always on | always on |
| `ai` | ollama, open-webui | **on by default** (`COMPOSE_PROFILES=ai`) | already enabled — this is what makes `docker compose up -d` boot the full advertised stack with one command |
| `management` | portainer | **off by default** | `COMPOSE_PROFILES=ai,management` (or just `management` for core+Portainer) |

**Core mode** (no AI, lowest RAM footprint — BRD target < 2 GB idle): set

```ini
COMPOSE_PROFILES=
```

in `.env`, then `docker compose up -d`. This is an `.env` edit, not a
different command — the "one-command promise" is preserved either way.

**Enabling Portainer:**

```ini
COMPOSE_PROFILES=ai,management
```

> ⚠️ **Security warning — read before enabling `management`.** Portainer
> is mounted with **`/var/run/docker.sock`** so it can manage the whole
> Docker host. Mounting the Docker socket into any container grants that
> container **root-equivalent access to the entire host** — it can create,
> inspect, or delete any other container (including ones outside Selfdom),
> read any bind-mounted file any container can read, and effectively run
> arbitrary commands as root on the host. Portainer only publishes port
> `9443` (HTTPS) and is gated behind its own login, but treat that login
> as equivalent to root on the machine: use a strong password, don't
> expose `9443` beyond your LAN, and only enable this profile if you
> actually want a container-management UI. This is the accepted, documented
> trade-off for the convenience Portainer provides — it is not a bug.

## Telemetry switches (zero-telemetry, G13)

Selfdom ships with telemetry/analytics explicitly disabled wherever a
bundled service phones home by default. Nothing here needs configuring —
it's listed for verifiability.

| Service | Switch | Where (compose.yaml) |
|---|---|---|
| Open WebUI | `ANONYMIZED_TELEMETRY: "False"` | `open-webui.environment` |
| Open WebUI | `DO_NOT_TRACK: "True"` | `open-webui.environment` |
| Open WebUI | `SCARF_NO_ANALYTICS: "True"` | `open-webui.environment` |
| Portainer | `--no-analytics` startup flag | `portainer.command` |

The other bundled services (FileBrowser, Jellyfin, Navidrome, Paperless-ngx,
SearXNG, Ollama, Homepage) do not phone home by default, so no additional
switch is needed for them.

## Homepage's allowed-hosts check

Homepage (v1.0+) validates the `Host` header of every request against an
allowlist before it will serve real dashboard data. Without
`HOMEPAGE_ALLOWED_HOSTS` set correctly, requests to the dashboard from
anything other than `localhost`/`127.0.0.1` on the container's *internal*
port still return HTTP 200, but the API call the page needs to render your
actual services fails validation — you'll see a broken or placeholder-looking
dashboard instead of your real service list. `HOMEPAGE_ALLOWED_HOSTS`
(shipped in `.env.example` as `localhost:8080,127.0.0.1:8080`, matching
Selfdom's published host port 8080) fixes access from the Docker host
itself; **add your server's LAN IP or hostname with the same port** if you
want other devices on your network to load it, e.g.:

```ini
HOMEPAGE_ALLOWED_HOSTS=localhost:8080,127.0.0.1:8080,192.168.1.10:8080
```

See the matching entry in [`docs/TROUBLESHOOTING.md`](TROUBLESHOOTING.md) if
you hit this after changing hosts/ports.

## Optional: GPU passthrough for Ollama

Ollama runs CPU-only by default — no GPU passthrough is configured out of
the box, by design (keeps the stack portable across hosts with no GPU). If
your host has an NVIDIA GPU and the NVIDIA Container Toolkit installed, you
can opt in by adding a `deploy.resources.reservations.devices` block (or the
older `runtime: nvidia` / `--gpus` equivalent) to the `ollama` service in
`compose.yaml`. Don't reinvent this syntax from scratch — follow Ollama's
own Docker + GPU guide, which documents the exact Compose block for both
NVIDIA and AMD GPUs: <https://github.com/ollama/ollama/blob/main/docs/gpu.mdx>.
General shape for NVIDIA (Compose GPU support, see
<https://docs.docker.com/compose/how-tos/gpu-support/>):

```yaml
  ollama:
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
```

Note Ollama publishes no host port and sits on both `selfdom` and
`selfdom-internal` — it needs the non-internal network purely for outbound
internet access to pull models (`internal: true` networks block all
external traffic by Docker design); it has no `ports:` mapping either way,
so it stays unreachable from the LAN/host regardless of network membership.

## Optional: hardware acceleration for Jellyfin

Jellyfin transcodes on the CPU by default — no `/dev/dri` (or equivalent)
device passthrough is configured out of the box. If your host has
supported hardware (Intel Quick Sync, VAAPI, NVENC, etc.), enable it by
adding the relevant `devices:` entry (e.g. `/dev/dri:/dev/dri` for
VAAPI/QSV) to the `jellyfin` service in `compose.yaml` and turning on
hardware acceleration in Jellyfin's own admin dashboard (Playback settings).
Follow Jellyfin's official hardware-acceleration guide for the
device/driver-specific details for your GPU:
<https://jellyfin.org/docs/general/post-install/transcoding/hardware-acceleration/>.

## OCR languages

Paperless-ngx OCRs every ingested document using Tesseract. The language is
controlled by `PAPERLESS_OCR_LANGUAGE` (default `eng`). Set it to any
Tesseract language code your documents need, e.g. `deu` (German), `fra`
(French), `pol` (Polish). Multiple languages can be combined with a `+`,
e.g. `PAPERLESS_OCR_LANGUAGE=eng+deu`, if your library is mixed-language —
see Paperless-ngx's own OCR configuration docs for the full list of
supported codes and combination syntax.
