<div align="center">

# 🏰 Selfdom

**Your data. Your hardware. Your kingdom.**
*One `docker compose up` to digital independence.*

[![CI](https://github.com/Dyzio18/selfdom/actions/workflows/ci.yml/badge.svg)](https://github.com/Dyzio18/selfdom/actions/workflows/ci.yml)
[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE)
[![Docker Compose](https://img.shields.io/badge/docker-compose-2496ED?logo=docker&logoColor=white)](https://docs.docker.com/compose/)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)
![Self-Hosted](https://img.shields.io/badge/self--hosted-100%25-success)

</div>

---

## What is Selfdom?

Selfdom is a complete, private cloud you run on your own hardware — files, media, notes, search, and local AI — deployed with a single `docker compose up`. No accounts with Big Tech. No subscriptions. No terms of service that change under your feet.

It was born from a simple conviction: **your data is not a product, and convenience should not cost you your privacy.** Instead of a dozen cloud services scraping your life, you get one curated stack, pre-configured to work out of the box — no DevOps degree required. Nothing leaves your machine unless you explicitly want it to.

This is not hosting. This is sovereignty.

## What's in the box

| Service                                                              | Replaces               | Purpose                                       |
| -------------------------------------------------------------------- | ---------------------- | --------------------------------------------- |
| 📁 [FileBrowser](https://github.com/filebrowser/filebrowser)          | Google Drive / Dropbox | Your files, on your disk, in your browser     |
| 🎬 [Jellyfin](https://jellyfin.org)                                   | Netflix / Plex         | Movies & TV from your own library             |
| 🎵 [Navidrome](https://www.navidrome.org)                             | Spotify                | Streaming your own music collection           |
| 📄 [Paperless-ngx](https://docs.paperless-ngx.com)                    | Evernote / paper chaos | Scans, documents & notes — searchable, tagged |
| 🔍 [SearXNG](https://docs.searxng.org)                                | Google Search          | Private, tracker-free metasearch              |
| 🧠 [Ollama](https://ollama.com) + [Open WebUI](https://openwebui.com) | ChatGPT                | Local AI chat — your prompts never leave home |

Every service runs in its own container, wired together on a private Docker network.

## Quick start

**Requirements:** Docker ≥ 24 with Compose v2, 8 GB RAM (16 GB recommended if you run local AI models), x86-64 or ARM64, and some disk space for your media.

```bash
# 1. Clone
git clone https://github.com/Dyzio18/selfdom.git
cd selfdom

# 2. Configure (set your paths, passwords, timezone)
cp .env.example .env
nano .env

# 3. Claim your kingdom
docker compose up -d
```

That's it. Your services are live:

| Service    | URL                     |
| ---------- | ----------------------- |
| Dashboard  | `http://localhost:8080` |
| Files      | `http://localhost:8081` |
| Jellyfin   | `http://localhost:8096` |
| Navidrome  | `http://localhost:4533` |
| Paperless  | `http://localhost:8000` |
| SearXNG    | `http://localhost:8888` |
| Open WebUI | `http://localhost:3000` |

> 💡 **First AI model:** `docker exec -it selfdom-ollama ollama pull llama3.2` — then open Open WebUI and chat, fully offline.

## Configuration

All configuration lives in a single `.env` file:

```ini
# Where your data lives
DATA_ROOT=/srv/selfdom
MEDIA_ROOT=/srv/media

# Basics
TZ=Europe/Warsaw
PUID=1000
PGID=1000

# Secrets — change these!
PAPERLESS_SECRET_KEY=change-me
```

Sensible defaults everywhere. Change what you want, ignore the rest.

## Updating

```bash
git pull
docker compose pull
docker compose up -d
```

## Backups

Everything that matters lives under `DATA_ROOT`. Back up that one directory and you can rebuild your entire kingdom on any machine:

```bash
./scripts/backup.sh
```

Stops the stack for a consistent snapshot, archives `DATA_ROOT`, restarts the
stack, and prints a ready-to-paste daily cron line. See
[docs/BACKUP.md](docs/BACKUP.md) for restore and migration steps.

## Roadmap

- [ ] Remote access via WireGuard / Tailscale guide
- [ ] Automatic HTTPS with Caddy + local DNS
- [ ] One-command encrypted off-site backups (restic)
- [ ] Optional profiles: photos (Immich), passwords (Vaultwarden), RSS (FreshRSS)
- [ ] ARM/Raspberry Pi 5 tested images

## Philosophy

1. **Ownership is not negotiable.** If you can't `tar` it, you don't own it.
2. **Privacy by default.** Zero telemetry, zero phoning home, zero exceptions.
3. **Simplicity is a feature.** One `.env`, one `compose.yaml`, no magic.
4. **Leave-ability.** Every service uses open formats — you can walk away anytime, data in hand.

## Contributing

Issues, ideas and PRs are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md), keep changes small and focused, and remember the prime directive: *simplicity is a feature*.

## License

Selfdom (the compose stack, scripts and documentation) is licensed under the [GNU AGPL v3](LICENSE) — free forever, and every improvement stays free, even when run as a service.

Each bundled application keeps its own upstream license (Jellyfin — GPL-2.0, Navidrome — GPL-3.0, Paperless-ngx — GPL-3.0, SearXNG — AGPL-3.0, Ollama — MIT, Open WebUI — BSD-3 with branding clause, FileBrowser — Apache-2.0). Selfdom does not modify or redistribute them; it orchestrates official images.

---

<div align="center">

*Built by people who read the terms of service — once — and decided never again.*

</div>