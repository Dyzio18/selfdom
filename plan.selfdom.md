# Selfdom — Implementation Plan v1.0

> **Purpose of this document:** a complete, self-contained brief for an AI agent (or human contributor) to implement Selfdom v0.1.0 from zero to a tagged release. Follow epics in order. Every task has Acceptance Criteria (AC) and a Verification command. A task is DONE only when its Verification passes.

---

## 0. Project definition

**Selfdom** is an open-source, self-hosted private cloud: a curated Docker Compose stack bundling FileBrowser, Jellyfin, Navidrome, Paperless-ngx, SearXNG, and Ollama + Open WebUI, plus a dashboard, backup scripts, and documentation.

**v0.1.0 scope (MVP):** single-host, single `compose.yaml`, one `.env`, LAN-only access (no reverse proxy / TLS — that's v0.2), amd64 + arm64.

**Compose profiles (BRD v1.1):** `ai` (Ollama + Open WebUI) — **enabled by default** via `COMPOSE_PROFILES=ai` in `.env`, so the one-command promise holds; empty `COMPOSE_PROFILES` = **core mode** (no AI, < 2 GB RAM); `management` (Portainer CE) — **disabled by default**, opt-in only.

**Out of scope for v0.1.0 (do NOT implement):** HTTPS/Caddy, WireGuard/Tailscale, Immich/Vaultwarden, multi-node, web installer, custom UI. If tempted — add to `ROADMAP.md` instead.

---

## 1. Guardrails for the AI implementer (non-negotiable)

**G1 — Official images only.** Use official/first-party images. Never build custom Dockerfiles, never fork upstream apps. Selfdom orchestrates; it does not modify.

**G2 — Pin everything.** No `:latest`. Every image pinned to an explicit version tag (e.g. `jellyfin/jellyfin:10.9.11`). Verify each tag exists before committing.

**G3 — Zero secrets in git.** Only `.env.example` with placeholder values (`change-me`) is committed. `.env` is gitignored. CI must fail if a real-looking secret is detected (gitleaks).

**G4 — Least exposure.** Only documented ports are published (see §3, E2-T2). Databases, Redis, and Ollama are attached to the internal network only — never published to the host.

**G5 — Healthchecks are mandatory.** Every service in `compose.yaml` defines a `healthcheck`. Dependent services use `depends_on: condition: service_healthy`.

**G6 — Simplicity is a feature.** One `compose.yaml`, one `.env`. No Kubernetes, no Swarm, no Makefile magic beyond simple scripts. If a solution needs a paragraph to justify, pick the simpler one.

**G7 — Data layout is sacred.** All persistent state lives under `${DATA_ROOT}` (config/db) and `${MEDIA_ROOT}` (media). Bind mounts only, no anonymous volumes. `docker compose down` must never destroy data; verify no `docker compose down -v` appears anywhere in docs or scripts.

**G8 — Scripts must pass shellcheck.** All shell scripts: `#!/usr/bin/env bash`, `set -euo pipefail`, shellcheck-clean, idempotent (safe to re-run).

**G9 — Conventional commits, small diffs.** One task = one commit/PR (`feat:`, `fix:`, `docs:`, `ci:`). Never bundle unrelated changes.

**G10 — Don't guess, verify.** Before using any image tag, env var, or port, check the upstream docs for the pinned version. If upstream config conflicts with this plan, follow upstream and note the deviation in the PR description.

**G11 — License hygiene.** Repo license is AGPL-3.0. Do not vendor/copy code from upstream projects into this repo.

**G12 — Every change keeps the stack green.** After every task: `docker compose config -q` passes and the smoke test (§5) still passes. Never leave `main` broken.

**G13 — Zero-telemetry, verified (BRD NFR-S4).** Any bundled service with upstream telemetry, analytics, or phone-home update checks must have it explicitly disabled in shipped config (e.g. Portainer analytics, Jellyfin update pings where applicable) and the disabling documented in `docs/CONFIGURATION.md`.

---

## 2. Global Definition of Done (release gate for v0.1.0)

- [ ] Fresh Ubuntu 24.04 VM: clone → `cp .env.example .env` → `docker compose up -d` → all services healthy within 5 min.
- [ ] Idle RAM (10 min after boot, no LLM loaded, `docker stats --no-stream`): full stack **< 3.5 GB**; core mode (`COMPOSE_PROFILES=""`) **< 2 GB** (BRD KPIs).
- [ ] All 7 web UIs reachable on documented ports; smoke test script exits 0.
- [ ] `ollama pull` of a small model works; Open WebUI completes a chat round-trip fully offline.
- [ ] Paperless ingests a sample PDF; SearXNG returns results; Jellyfin/Navidrome scan sample libraries; FileBrowser login works.
- [ ] Backup script produces an archive; restore on a clean host completes in **< 30 min (RTO)** with data intact; daily cron example documented (**RPO ≤ 24 h**).
- [ ] CI green: compose validation, shellcheck, gitleaks, smoke test.
- [ ] Docs complete (README, INSTALL, CONFIGURATION, BACKUP, TROUBLESHOOTING, CONTRIBUTING, SECURITY, ROADMAP, CHANGELOG).
- [ ] Works on amd64 and arm64 (CI matrix or manual verification noted in release).
- [ ] Tag `v0.1.0` with changelog.

---

## 3. Reference contract (single source of truth)

**Published ports (host):**

| Service                                            | Port         | Container   |
| -------------------------------------------------- | ------------ | ----------- |
| Dashboard (Homepage)                               | 8080         | homepage    |
| FileBrowser                                        | 8081         | filebrowser |
| Jellyfin                                           | 8096         | jellyfin    |
| Navidrome                                          | 4533         | navidrome   |
| Paperless-ngx                                      | 8000         | paperless   |
| SearXNG                                            | 8888         | searxng     |
| Open WebUI                                         | 3000         | open-webui  |
| Portainer *(profile `management`, off by default)* | 9443 (HTTPS) | portainer   |

> ⚠️ Portainer's edge-agent port **8000 must NOT be published** — it collides with Paperless. Publish 9443 only.

**Internal-only (never published):** paperless-redis, paperless-db (Postgres), ollama (11434).

**Networks:** `selfdom` (default, all services), `selfdom-internal` (`internal: true` — db/redis/ollama + their consumers).

**`.env` contract (minimum):** `DATA_ROOT`, `MEDIA_ROOT`, `TZ`, `PUID`, `PGID`, `COMPOSE_PROFILES` (default `ai`), `PAPERLESS_SECRET_KEY`, `PAPERLESS_DB_PASSWORD`, `SEARXNG_SECRET`, `PAPERLESS_ADMIN_USER`, `PAPERLESS_ADMIN_PASSWORD`.

**Directory layout:**

```
selfdom/
├── compose.yaml
├── .env.example
├── config/            # static config shipped with repo (searxng, homepage)
├── scripts/           # backup.sh, restore.sh, smoke-test.sh, preflight.sh
├── docs/              # INSTALL, CONFIGURATION, BACKUP, TROUBLESHOOTING
├── .github/workflows/ci.yml
├── LICENSE  README.md  CONTRIBUTING.md  SECURITY.md  ROADMAP.md  CHANGELOG.md
```

---

## 4. Epics & tasks

### EPIC 1 — Repository scaffolding
*Goal: repo skeleton, governance files, hygiene.*

**E1-T1 — Init repo structure**
AC: directory layout from §3 exists; `.gitignore` covers `.env`, `data/`, `*.tar.gz`, editor junk.
Verify: `git ls-files` shows no `.env`; tree matches §3.

**E1-T2 — Governance files**
AC: `LICENSE` = full AGPL-3.0 text; `README.md` (already written — use as-is, fix repo URL); `CONTRIBUTING.md` (how to PR, conventional commits, one-task-one-PR); `SECURITY.md` (private disclosure contact); `ROADMAP.md` (items from README roadmap); `CHANGELOG.md` (Keep-a-Changelog format, `Unreleased` section).
Verify: all files non-empty; `grep -c "GNU AFFERO" LICENSE` ≥ 1.

**E1-T3 — `.env.example`**
AC: contains every var from §3 contract with safe placeholders and one-line comments; no real secrets.
Verify: `grep -E "change-me|example" .env.example` matches all secret vars; gitleaks passes.

---

### EPIC 2 — Core compose infrastructure
*Goal: skeleton `compose.yaml` that all services plug into.*

**E2-T1 — Networks & conventions**
AC: `selfdom` + `selfdom-internal` (internal: true) networks defined; top-level `x-common` anchor with `restart: unless-stopped`, `TZ`, logging limits (json-file, max-size 10m, max-file 3).
Verify: `docker compose config -q` exits 0.

**E2-T2 — Port & volume contract enforced**
AC: compose uses only §3 ports; every service mounts under `${DATA_ROOT}/<service>`; no anonymous volumes.
Verify: `docker compose config | grep -E "published"` matches §3 exactly; no `volumes:` blocks without explicit host path.

**E2-T3 — Preflight script**
AC: `scripts/preflight.sh` checks: Docker ≥ 24, Compose v2, free RAM, `.env` exists, `DATA_ROOT`/`MEDIA_ROOT` writable, ports from §3 free. Clear error messages, exit 1 on failure.
Verify: shellcheck clean; run on host without `.env` → exits 1 with message; with valid setup → exits 0.

---

### EPIC 3 — Services
*Goal: each service healthy and functional. One task = one service = one PR. Common AC for every service task: image pinned (G2), healthcheck defined (G5), data under `${DATA_ROOT}` (G7), correct network placement (G4), `docker compose config -q` passes.*

**E3-T1 — FileBrowser** (port 8081)
AC: persists db/config under `${DATA_ROOT}/filebrowser`; serves `${MEDIA_ROOT}` as browsable root; runs as `PUID:PGID`.
Verify: `curl -fs localhost:8081/health`; login with default creds documented in INSTALL; upload+download a test file.

**E3-T2 — Jellyfin** (port 8096)
AC: `${MEDIA_ROOT}/movies` and `${MEDIA_ROOT}/tv` mounted read-only; config under `${DATA_ROOT}/jellyfin`; hardware acceleration NOT enabled by default (documented as optional in CONFIGURATION.md).
Verify: `curl -fs localhost:8096/health` returns `Healthy`; wizard loads; sample video file appears after library scan.

**E3-T3 — Navidrome** (port 4533)
AC: `${MEDIA_ROOT}/music` read-only; data under `${DATA_ROOT}/navidrome`; `ND_SCANSCHEDULE=1h`.
Verify: `curl -fs localhost:4533/ping` returns ok; sample mp3 appears after scan.

**E3-T4 — Paperless-ngx + Redis + Postgres** (port 8000)
AC: redis + postgres on `selfdom-internal` only (G4); Paperless `depends_on` both with `service_healthy`; consume dir `${DATA_ROOT}/paperless/consume`; admin auto-created from `.env` vars; OCR language configurable (`PAPERLESS_OCR_LANGUAGE`, default `eng`).
Verify: `curl -fs localhost:8000` returns login page; drop sample PDF into consume dir → document appears via API (`curl -u admin` documents endpoint) within 2 min; `docker compose port paperless-db 5432` returns nothing (not published).

**E3-T5 — SearXNG** (port 8888)
AC: `SEARXNG_SECRET` from `.env`; shipped `config/searxng/settings.yml` with sane engine defaults; limiter enabled.
Verify: `curl -fs "localhost:8888/search?q=test&format=json"` returns JSON with results.

**E3-T6 — Ollama + Open WebUI** (WebUI 3000, Ollama internal, profile `ai`)
AC: both services guarded by `profiles: ["ai"]` (enabled by default via `COMPOSE_PROFILES=ai` in `.env.example`); Ollama on `selfdom-internal` only, model store under `${DATA_ROOT}/ollama`; Open WebUI wired via `OLLAMA_BASE_URL=http://ollama:11434`; WebUI data under `${DATA_ROOT}/open-webui`; GPU passthrough documented as optional, not default; Open WebUI telemetry disabled (G13).
Verify: `docker compose exec ollama ollama pull qwen2.5:0.5b` succeeds; chat completion via Open WebUI API returns a response; `curl localhost:11434` from host FAILS (not exposed).

**E3-T7 — Dashboard (Homepage)** (port 8080)
AC: `gethomepage/homepage` pinned; shipped `config/homepage/` lists all services with correct links/icons; reads no secrets.
Verify: `curl -fs localhost:8080` returns 200; page links match §3 ports.

**E3-T8 — Portainer CE (OPTIONAL, profile `management`, off by default)** (port 9443)
AC: guarded by `profiles: ["management"]`; publishes **9443 only** (edge port 8000 must NOT be mapped — collides with Paperless, see §3); mounts `/var/run/docker.sock`; analytics/telemetry disabled and documented (G13); `docs/CONFIGURATION.md` carries an explicit warning that docker.sock grants root-equivalent host access (BRD NFR-S5).
Verify: default `docker compose up -d` does NOT create a portainer container; `COMPOSE_PROFILES=ai,management docker compose up -d` starts it; `curl -kfs https://localhost:9443` returns 200; `docker compose --profile management config` shows no `8000` mapping for portainer.

---

### EPIC 4 — Operations scripts
*Goal: backup, restore, smoke test.*

**E4-T1 — `scripts/backup.sh`**
AC: stops stack (or uses `docker compose pause`), tars `${DATA_ROOT}` to `selfdom-backup-YYYY-MM-DD.tar.gz`, restarts stack; `--output-dir` flag; excludes ollama model blobs by default with `--full` flag to include them (documented — models are re-pullable, saves GBs); on success prints a ready-to-paste daily cron line (RPO ≤ 24 h, BRD NFR-D3).
Verify: shellcheck clean; run → archive exists, non-empty, stack healthy after; archive lists `paperless/` content via `tar -tzf`.

**E4-T2 — `scripts/restore.sh`**
AC: takes archive path; refuses to overwrite non-empty `DATA_ROOT` without `--force`; restores and starts stack.
Verify: on clean host: restore E4-T1 archive → Paperless document from E3-T4 is present.

**E4-T3 — `scripts/smoke-test.sh`**
AC: waits for all healthchecks (timeout 300s), curls every endpoint from §3 verification commands (skipping services whose profile is inactive), prints per-service PASS/FAIL table plus total idle RAM from `docker stats --no-stream` (info line for BRD KPI), exit 0 only if all active-profile checks pass.
Verify: shellcheck clean; full stack → exit 0; stop one service → exit 1 naming it.

---

### EPIC 5 — CI/CD
*Goal: every PR proves the stack is sane.*

**E5-T1 — GitHub Actions: static checks**
AC: workflow runs on PR + main: `docker compose config -q` (with `.env.example` copied to `.env`), shellcheck on `scripts/*.sh`, gitleaks, markdown link check on docs.
Verify: CI green on main; introduce a `:latest` tag in a test branch → add a grep step that fails CI on `:latest` (guard G2 automated).

**E5-T2 — GitHub Actions: smoke test**
AC: job boots the full stack on ubuntu-latest runner (skip ollama model pull — set a `SMOKE_SKIP_MODEL=1` path in smoke-test.sh), runs `smoke-test.sh`, uploads `docker compose logs` as artifact on failure.
Verify: CI run green; artifact present on a forced failure.

**E5-T3 — arm64 verification**
AC: either QEMU-based compose-config + image-manifest check (all pinned images publish arm64), or documented manual Pi5 test in release notes.
Verify: script listing each image → `docker manifest inspect` contains `arm64`.

---

### EPIC 6 — Documentation
*Goal: a non-DevOps person succeeds on first try.*

**E6-T1 — `docs/INSTALL.md`** — prerequisites, step-by-step, first-login creds per service, first AI model pull.
**E6-T2 — `docs/CONFIGURATION.md`** — every `.env` var; Compose profiles (`ai` default, core mode, `management` + docker.sock warning); telemetry switches per service (G13); optional: GPU for Ollama, HW-accel for Jellyfin, OCR languages.
**E6-T3 — `docs/BACKUP.md`** — backup/restore walkthrough, what's excluded, migration to new host.
**E6-T4 — `docs/TROUBLESHOOTING.md`** — top 10 failure modes (port in use, permissions/PUID, low RAM + ollama, healthcheck timeouts) with fixes.
AC (all): every command copy-pasteable and tested; no dead links.
Verify: markdown link checker passes; a fresh-VM run following INSTALL.md alone reaches Global DoD item 1.

---

### EPIC 7 — Release v0.1.0
**E7-T1 — Release**
AC: Global DoD (§2) fully checked; `CHANGELOG.md` updated; git tag `v0.1.0`; GitHub Release with notes + known limitations (LAN-only, no TLS) + roadmap link.
Verify: `git tag` lists v0.1.0; release page renders; clone-at-tag passes smoke test.

---

## 5. Execution order & checkpoints

```
E1 (scaffold) → E2 (core) → E3-T1..T8 (services, any order after E2,
   except E3-T6 WebUI depends on Ollama; E3-T7 dashboard LAST of the
   default stack; E3-T8 Portainer is optional and can ship anytime)
→ E4 (ops scripts) → E5 (CI) → E6 (docs) → E7 (release)
```

**Checkpoint α (after E2):** empty-but-valid compose boots networks, preflight works.
**Checkpoint β (after E3):** full stack healthy, manual verification of each service.
**Checkpoint γ (after E5):** CI green on a from-scratch clone.
**Checkpoint RC (before E7):** fresh-VM end-to-end run by a human.

---

## 6. Plan self-verification (already checked — do not re-litigate)

- **Port collisions:** none; all 7 published ports unique; Paperless moved off 8080 conflict by design (dashboard owns 8080).
- **Dependency order:** Paperless → redis+postgres and WebUI → Ollama expressed via `depends_on: service_healthy`; both DB and Ollama internal-only satisfies G4.
- **Resource floor:** stack minus AI ≈ 2–3 GB RAM; qwen2.5:0.5b chosen for CI/smoke because it runs on 8 GB hosts and tiny runners.
- **CI feasibility:** GitHub runners (7 GB RAM) can boot the stack if model pull is skipped — hence `SMOKE_SKIP_MODEL` in E4-T3/E5-T2.
- **Data-safety:** G7 + backup excluding re-pullable model blobs keeps archives small and restores honest.
- **Portainer collision (BRD FR-9):** Portainer's default edge-agent port 8000 collides with Paperless — resolved by publishing 9443 only; automated check in E3-T8 Verify.
- **One-command promise vs profiles:** solved via `COMPOSE_PROFILES=ai` shipped in `.env.example` — plain `docker compose up -d` still boots the full advertised stack; core mode is an edit, not an extra command.
- **Telemetry claim (BRD NFR-S4):** "zero telemetry" is now a guardrail (G13) with per-service disabling, not just marketing copy — Portainer and Open WebUI are the known offenders to switch off.
- **Known open risk:** pinned versions in this plan must be resolved to current stable tags at implementation time (G10) — do not copy tags from memory.