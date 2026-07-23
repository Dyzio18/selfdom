# TODO — open items around v0.1.0

Everything in the plan (E1–E7) is implemented, live-verified, and
committed — see `PROGRESS.md` for full evidence. This file tracks what's
left, updated during the pre-release cleanup pass.

## Carried into the release (no further action, decision made)

### 1. Ollama network placement deviates from guardrail G4

`compose.yaml`'s `ollama` service is attached to **both** `selfdom` and
`selfdom-internal` (not `selfdom-internal` alone, as G4's literal text
and plan §3 say). Reason: `internal: true` networks block *all* outbound
traffic by Docker design (verified empirically — DNS lookups `SERVFAIL`
on a throwaway `--internal` test network, succeed instantly on a normal
one). Ollama on `selfdom-internal` alone makes `ollama pull` permanently
impossible, which directly contradicts E3-T6's own Verify command.

The fix preserves G4's actual security intent — Ollama still publishes
no `ports:` and is confirmed unreachable from the host/LAN
(`docker inspect` → `"11434/tcp": null`) — while allowing the internet
egress the task itself requires. Full reasoning: `PROGRESS.md`, E3-T6
section. Flagged at checkpoint β and again at the E7 Global DoD pass;
carried forward into the v0.1.0 release as-is. Revisit post-release if
you'd rather solve it a different way (e.g. a manual `docker compose
exec` pull workaround instead of dual-network membership).

### 2. CI has never actually run

Nothing was pushed before this release. Every check in
`.github/workflows/ci.yml` has been run locally with the exact same
commands/tools and all pass, but a real Actions run also exercises
things that can't be verified locally (pinned marketplace action
versions resolving, `gitleaks-action`'s license-check behavior,
`ubuntu-latest` runner RAM headroom, the failure-path artifact upload).
Will self-resolve the moment the release push happens and CI runs for
real — check the Actions tab after pushing `implement/v0.1.0` to confirm
green before treating this as fully closed.

## Resolved during pre-release cleanup

- **`scripts/backup.sh`'s printed cron line had unquoted paths** — fixed,
  commit `2912954`.
- **`restore.sh`'s no-auto-restart-on-failure behavior** — kept as-is
  (safer default for a disaster-recovery operation) and now documented
  in `docs/BACKUP.md`, commit `cceb7d3`.
- **README's "Backups" section showed raw commands** instead of the real
  script — now points at `scripts/backup.sh`, commit `cceb7d3`.
- **`backup.sh` restarts the whole stack**, not just services that were
  running before — confirmed working-as-designed (script's documented
  behavior), not changed. Per-service tracking would add real complexity
  (G6) for a low-likelihood scenario on a single-operator home server.
- **No lock against concurrent `backup.sh` runs** — same call: accepted
  as a known, low-probability limitation rather than adding `flock`
  machinery for it (G6).
- Removed `docs/.gitkeep`/`scripts/.gitkeep` (directories have real
  content now), removed local test scratch (`data/`, `media/`, ~1.4 GB,
  gitignored, never committed).

## Not blocking, informational only

### 3. Jellyfin `Startup/*` API returns 404 if called too soon after "healthy"

Jellyfin's Docker healthcheck reports healthy ~15–45s before its
ASP.NET routing layer finishes registering the `/Startup/*` endpoints.
Not user-facing (`docs/INSTALL.md` correctly uses the in-browser wizard;
`smoke-test.sh` never touches this API) — only matters for a fully
headless Jellyfin bootstrap script, which doesn't exist. No action
needed unless that changes.

### 4. `RELEASE_NOTES_v0.1.0.md`

Staging file at repo root (not part of the plan §3 directory layout),
used to fill in the GitHub Release description. Delete it once the
Release is published — its content lives on in the Release itself and
in `CHANGELOG.md`.
