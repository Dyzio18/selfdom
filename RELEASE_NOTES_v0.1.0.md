# Selfdom v0.1.0 — Release Notes (draft)

> **Staging file, not shipped repo content.** This is a draft for a human
> to paste into the GitHub Release UI when creating the `v0.1.0` tag/release.
> It is not part of Selfdom's documentation set and can be deleted once used.

## Selfdom v0.1.0 — your data, your hardware, your kingdom

Selfdom is an open-source, self-hosted private cloud: a single
`docker compose up` brings up files, media, documents, private search,
and local AI on your own hardware. No accounts, no subscriptions, no
telemetry.

This is the first tagged release — a complete, curated MVP.

## What's in the box

| Service | Purpose | Port |
|---|---|---|
| Dashboard (Homepage) | Landing page linking every service | 8080 |
| FileBrowser | Web file manager over your media/files | 8081 |
| Jellyfin | Movies & TV from your own library | 8096 |
| Navidrome | Stream your own music collection | 4533 |
| Paperless-ngx | Document management with OCR | 8000 |
| SearXNG | Private, tracker-free metasearch | 8888 |
| Ollama + Open WebUI | Local AI chat (enabled by default, profile `ai`) | 3000 |
| Portainer CE *(opt-in, profile `management`)* | Docker management UI | 9443 |

Every service runs official upstream images only, pinned to an exact
version (no `:latest`), on a private Docker network, with healthchecks
and `depends_on: service_healthy` wiring where needed. All persistent
state lives under `${DATA_ROOT}`/`${MEDIA_ROOT}` as plain bind mounts —
nothing hides in an anonymous Docker volume, so `tar`-ing `DATA_ROOT` is
a real, complete backup.

**Verified on this release:**
- Full stack boots to all-healthy in well under 5 minutes on a real
  Linux VM (Colima/arm64), amd64 + arm64 image manifests confirmed for
  every pinned image.
- Idle RAM (10 min after boot, no LLM loaded): full stack (`ai` profile
  default) and core mode (`COMPOSE_PROFILES=""`) both measured within
  the BRD KPI budgets — see `PROGRESS.md`'s Global DoD section for the
  exact numbers and raw `docker stats` output.
- `ollama pull qwen2.5:0.5b` and a full offline Open WebUI chat
  round-trip both verified live.
- Paperless PDF ingestion, SearXNG search, Jellyfin/Navidrome library
  scans, and FileBrowser login all verified against real sample data.
- `scripts/backup.sh` / `scripts/restore.sh` verified end-to-end
  (archive → clean-host restore, well under the 30-minute RTO target).

Ops tooling: `scripts/preflight.sh` (pre-flight environment checks),
`scripts/backup.sh` / `scripts/restore.sh` (tar-based backup/restore,
daily-cron example printed on success), `scripts/smoke-test.sh`
(post-boot health + endpoint verification), `scripts/verify-arm64.sh`
(multi-arch image manifest check). CI runs static checks (compose
config validation, shellcheck, gitleaks, markdown link check), a
full-stack smoke test, and an arm64 manifest check on every PR.

## Known limitations (v0.1.0 scope, by design)

- **LAN-only access. No HTTPS/TLS, no reverse proxy.** Every service is
  published directly on plain HTTP (Portainer is HTTPS but
  self-signed). Do not expose these ports directly to the public
  internet. Automatic HTTPS via Caddy + local DNS, and a WireGuard/
  Tailscale remote-access guide, are both planned for **v0.2** — see
  [`ROADMAP.md`](ROADMAP.md).
- Single host only — no multi-node support.
- No web installer, no custom UI — configuration is a single `.env`
  file and `compose.yaml`, by design (see the project's "simplicity is
  a feature" philosophy in `README.md`).
- Off-site/encrypted backups are out of scope — `scripts/backup.sh`
  produces a local tar archive; where you copy it is up to you.

Full roadmap: [`ROADMAP.md`](ROADMAP.md).

## Open items — read before treating this as a final sign-off

These two items are deliberately **not** hidden or glossed over; a
human should read and consciously accept both before publishing this
release:

1. **Ollama network placement awaiting explicit human sign-off.**
   `compose.yaml` attaches the `ollama` service to *both* `selfdom` and
   `selfdom-internal` (not `selfdom-internal` alone, as plan §3's
   literal text and guardrail G4 describe). This was a deliberate,
   documented deviation made during implementation (see `PROGRESS.md`,
   epic E3-T6): Docker's `internal: true` networks block *all* outbound
   traffic, which would make `ollama pull` permanently impossible —
   directly contradicting that same task's own required verification
   step. Ollama still publishes **no ports** to the host (confirmed via
   `docker inspect` — `"11434/tcp": null`), so it remains unreachable
   from the LAN/host either way; the change only affects whether the
   container itself can reach the internet to pull models. This is a
   judgment call on an internal contradiction in the plan, not
   something that should ship silently — please review the full
   reasoning in `PROGRESS.md` (E3-T6) and confirm you're comfortable
   with it before this release is considered final.
2. **CI has never actually run.** No commit in this project has been
   pushed to a remote, so "CI green" (`.github/workflows/ci.yml`) has
   never been observed executing on real GitHub Actions infrastructure.
   Every job's equivalent commands were run locally, for real, as a
   final pre-release check (`docker compose config -q`, `shellcheck`,
   `gitleaks detect`, `scripts/smoke-test.sh`, `scripts/verify-arm64.sh`,
   the pinned `lychee` link check, and `actionlint` against the
   workflow YAML) — full output logged in `PROGRESS.md`'s Global DoD
   section. Treat CI as **locally-equivalent verified, not
   Actions-verified**, until the first real push produces a green run.

## Architecture / platform support

Tested via a real Linux VM (Colima on Apple Silicon, arm64) for this
release cycle — see `PROGRESS.md` for the honest caveat that this is
not a literal fresh Ubuntu 24.04 install, though it is a real,
independent Linux kernel/userspace boot, not a container-in-container
shortcut. Every pinned image is confirmed via `docker manifest inspect`
to publish both `linux/amd64` and `linux/arm64` (`scripts/
verify-arm64.sh`, run both standalone and as a CI job).

## Upgrading

This is the first release — nothing to upgrade from. Future releases
will document upgrade steps here and in `README.md`'s "Updating"
section.

## License

AGPL-3.0. See [`LICENSE`](LICENSE). Each bundled application keeps its
own upstream license — see `README.md` for the full list.
