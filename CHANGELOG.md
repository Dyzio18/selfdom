# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-07-23

Initial release. Selfdom v0.1.0 is a single-host, LAN-only, one-command
self-hosted private cloud: `cp .env.example .env && docker compose up -d`
brings up a curated stack of eight open-source services behind one
`compose.yaml` and one `.env`.

### Added

- **Repository scaffolding**: directory layout, `.gitignore`, governance
  files (`LICENSE` — AGPL-3.0, `CONTRIBUTING.md`, `SECURITY.md`,
  `ROADMAP.md`), `.env.example` with every required variable documented.
- **Core compose infrastructure**: `selfdom` + `selfdom-internal`
  (`internal: true`) networks; shared `x-common` anchor (restart policy,
  log rotation); enforced port/volume contract (bind mounts only under
  `${DATA_ROOT}`/`${MEDIA_ROOT}`, no anonymous volumes); `scripts/
  preflight.sh` pre-flight environment checks.
- **Services** (all pinned images, healthchecks, `PUID`/`PGID` where
  applicable):
  - FileBrowser (port 8081) — web file manager over `${MEDIA_ROOT}`.
  - Jellyfin (port 8096) — media server, read-only `movies`/`tv` mounts.
  - Navidrome (port 4533) — music streaming, read-only `music` mount.
  - Paperless-ngx + Postgres + Valkey (port 8000) — document management
    with OCR, auto-created admin account, configurable OCR language.
  - SearXNG (port 8888) — private metasearch engine, limiter enabled.
  - Ollama + Open WebUI (port 3000, profile `ai`, enabled by default) —
    local LLM chat, model store under `${DATA_ROOT}/ollama`.
  - Homepage dashboard (port 8080) — single landing page linking every
    service.
  - Portainer CE (port 9443, profile `management`, opt-in) — Docker
    management UI; `docker.sock` access explicitly documented as
    root-equivalent.
- **Operations scripts**: `scripts/backup.sh` (tars `${DATA_ROOT}`,
  `--output-dir` flag, excludes re-pullable Ollama model blobs by
  default with a `--full` opt-in, prints a ready-to-paste daily cron
  line), `scripts/restore.sh` (refuses to overwrite a non-empty
  `DATA_ROOT` without `--force`), `scripts/smoke-test.sh` (waits for
  every active-profile healthcheck, hits every service's verification
  endpoint, prints a PASS/FAIL table and idle RAM usage),
  `scripts/verify-arm64.sh` (confirms every pinned image publishes
  both amd64 and arm64 manifests).
- **CI/CD** (`.github/workflows/ci.yml`): static checks (compose config
  validation, `:latest`/unpinned-tag guard, shellcheck, gitleaks,
  markdown link check), a full-stack smoke-test job on `ubuntu-latest`,
  and an arm64 image-manifest verification job.
- **Documentation**: `README.md`, `docs/INSTALL.md`, `docs/
  CONFIGURATION.md` (every `.env` var, Compose profiles, telemetry
  opt-outs, optional GPU/hardware-acceleration), `docs/BACKUP.md`
  (backup/restore/migration walkthrough), `docs/TROUBLESHOOTING.md`
  (top failure modes and fixes).

### Known limitations (see `ROADMAP.md` for what's planned)

- LAN-only access — no reverse proxy, no HTTPS/TLS termination (v0.2).
- No remote-access story (WireGuard/Tailscale) yet (v0.2).
- Single-host only; no multi-node support.
