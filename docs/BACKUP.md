# Backup, restore, and migration

Selfdom's data-safety rule (G7): **all persistent state lives under
`DATA_ROOT`**, as plain bind-mounted directories — no Docker volumes, no
proprietary formats. `scripts/backup.sh` and `scripts/restore.sh` wrap the
obvious `tar` workflow with the safety checks worth automating.

## What's backed up — and what isn't

`scripts/backup.sh` archives **`DATA_ROOT` only**. Concretely, that's
service config, databases, the Paperless consume/export dirs, Open WebUI
data, and (unless excluded, see below) the Ollama model store.

**Not included in the archive — back these up separately:**

- **`.env`** — lives at the repo root, not under `DATA_ROOT`. It holds your
  `PAPERLESS_SECRET_KEY`, DB password, and admin credentials; without it a
  restored stack won't boot with the same identity/secrets. Copy it
  alongside the archive (e.g. into your password manager or an encrypted
  location) whenever you rotate secrets.
- **`MEDIA_ROOT`** — your movies/TV/music library is *not* archived by
  `backup.sh`. This is intentional: media libraries are typically far
  larger than config/db state and are usually already backed up (or
  reproducible) by other means. Back it up with whatever bulk-storage
  strategy fits its size (rsync, a separate NAS snapshot, etc.).
- **`config/`** (`config/searxng`, `config/homepage`) — these are static
  files shipped *with the git repository*, not runtime state under
  `DATA_ROOT`. They're already versioned in git; if you've customized them
  locally, commit those changes (or keep your own copy) separately.
- **Ollama model blobs** (`DATA_ROOT/ollama/models`) — excluded from the
  archive **by default** because they're large and trivially re-pullable
  with `ollama pull <model>`. Pass `--full` to include them if you'd rather
  not re-download.

## Running a backup

```bash
./scripts/backup.sh
```

This stops the stack (only if it was running — safe on a cold host too),
archives `DATA_ROOT` to `selfdom-backup-YYYY-MM-DD.tar.gz` in the repo root,
restarts the stack, and prints a ready-to-paste daily cron line. Example
output from a real run:

```
Stopping stack for a consistent snapshot...
Archiving /srv/selfdom -> ./selfdom-backup-2026-07-23.tar.gz ...
Backup complete: ./selfdom-backup-2026-07-23.tar.gz (817M)
Note: Ollama model blobs were excluded (re-pull with 'ollama pull'; use --full to include them).

Daily backup (RPO <= 24h) — paste into 'crontab -e':
30 3 * * * cd '/path/to/selfdom' && ./scripts/backup.sh --output-dir '/path/to/selfdom' >> '/path/to/selfdom'/backup.log 2>&1
Restarting stack...
```

Useful flags:

```bash
./scripts/backup.sh --output-dir /path/to/backups   # write the archive elsewhere
./scripts/backup.sh --full                           # also include Ollama model blobs
```

The stack is stopped (not `docker compose down`) for the duration of the
archive step only, to guarantee a consistent snapshot — databases and
SQLite-style files must not change mid-`tar`. It is restarted automatically
even if the archive step fails (an `EXIT` trap covers this), and it is only
restarted if it was actually running when the script began.

**Daily backups (RPO ≤ 24 h):** paste the cron line the script prints into
`crontab -e`. Re-running on the same day safely overwrites that day's
archive (atomic `.partial` + `mv`), so the script is idempotent.

## Restoring

```bash
./scripts/restore.sh selfdom-backup-2026-07-23.tar.gz
```

This validates the archive is readable, refuses to touch a **non-empty**
`DATA_ROOT` unless you pass `--force`, stops the stack, extracts the
archive into `DATA_ROOT`, and starts the stack again.

On a genuinely clean host (empty or nonexistent `DATA_ROOT`) this just
works:

```bash
$ ./scripts/restore.sh selfdom-backup-2026-07-23.tar.gz
Stopping stack before restore...
Restoring selfdom-backup-2026-07-23.tar.gz -> /srv/selfdom ...
Starting stack...
Restore complete. Check service health with: docker compose ps
```

If `DATA_ROOT` already has content (e.g. you're restoring over an existing
install), the script refuses by default:

```
ERROR: DATA_ROOT=/srv/selfdom is not empty — refusing to overwrite.
       Re-run with --force to extract over the existing data.
```

`--force` extracts the archive **over** the existing files (paths present
in the archive are overwritten) but **never deletes anything** — restore
can't destroy data even when forced (G7). If you want a truly clean
restore over an existing install, point `DATA_ROOT` at an empty directory
instead of forcing.

Archives made without `--full` don't contain Ollama models — after
restoring, re-pull what you need:

```bash
docker compose exec ollama ollama pull llama3.2
```

**If extraction itself fails partway** (disk full, process killed) —
unlike `backup.sh`, `restore.sh` does **not** automatically restart the
stack afterward. This is deliberate: auto-restarting could bring services
up against a silently half-extracted `DATA_ROOT`, which is worse than
stopping and letting you inspect it first for a disaster-recovery
operation. Check `DATA_ROOT` by hand, then either re-run `restore.sh
--force` from the same archive or start the stack manually once you're
satisfied the data looks right.

## Migrating to a new host

1. On the old host, take a fresh backup (include `--full` if you don't want
   to re-download AI models on the new host):
   ```bash
   ./scripts/backup.sh --full
   ```
2. Copy the resulting `selfdom-backup-*.tar.gz` **and your `.env` file** to
   the new host (see [What's backed up](#whats-backed-up--and-what-isnt) —
   `.env` is not in the archive).
3. Copy your `MEDIA_ROOT` contents to the new host separately (rsync, an
   external drive, whatever fits its size) — also not in the archive.
4. On the new host: clone the repo, place your copied `.env` at the repo
   root (double-check `DATA_ROOT`/`MEDIA_ROOT` paths in it match the new
   host's layout), run `./scripts/preflight.sh` to confirm the host is
   ready, then restore:
   ```bash
   git clone https://github.com/Dyzio18/selfdom.git
   cd selfdom
   cp /path/to/copied/.env .env    # your original .env, not .env.example
   ./scripts/preflight.sh
   ./scripts/restore.sh /path/to/selfdom-backup-*.tar.gz
   ```
5. Confirm everything came across:
   ```bash
   ./scripts/smoke-test.sh
   ```

This full backup → restore → migrate path (including a simulated "new host"
with a fresh, empty `DATA_ROOT`) was run end-to-end while writing this
guide: FileBrowser's admin credentials, Paperless's admin login, and the
rest of the stack all came up healthy and correctly configured on the
"new host" afterward, well within the RTO target of 30 minutes (a
~800 MB archive restores in well under a minute — most of the time is the
containers' own healthcheck `start_period`).
