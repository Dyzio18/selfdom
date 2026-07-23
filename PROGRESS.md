# Progress Log — Selfdom v0.1.0

Format: Task ID | status | verification snippet | deviations.

## EPIC 1 — Repository scaffolding

### E1-T1 — Init repo structure
**Status:** DONE
**AC:** directory layout from §3 exists; `.gitignore` covers `.env`, `data/`, `*.tar.gz`, editor junk.
**Verify:**
```
$ git ls-files | grep -c '^\.env$'
0
$ find . -path './.git' -prune -o -print | sort
./.github ./.github/workflows ./.gitignore ./config ./config/.gitkeep
./docs ./docs/.gitkeep ./LICENSE ./plan.selfdom.md ./prd.selfdom.md
./prompt ./README.md ./scripts ./scripts/.gitkeep
```
**Deviations:** Added `plan.selfdom.md`/`prd.selfdom.md` to git as top-level
reference docs (not in §3 tree, but valuable project history; low risk,
no scope creep on implementation). `prompt` (operator instructions) kept
untracked via `.gitignore` — not project content.
Commit: `830c401`

### E1-T2 — Governance files
**Status:** DONE
**AC:** LICENSE = full AGPL-3.0 text; README as-is with fixed repo URL;
CONTRIBUTING.md; SECURITY.md; ROADMAP.md; CHANGELOG.md (Keep-a-Changelog,
Unreleased section).
**Verify:**
```
$ grep -c "GNU AFFERO" LICENSE
1
$ wc -c LICENSE README.md CONTRIBUTING.md SECURITY.md ROADMAP.md CHANGELOG.md
34523 5521 2003 1495 707 404   (all non-empty)
```
**Deviations:** none.
Commit: `1359654`

### E1-T3 — `.env.example`
**Status:** DONE
**AC:** contains every var from §3 contract with safe placeholders and
one-line comments; no real secrets.
**Verify:**
```
$ grep -E "change-me|example" .env.example
# Copy this file to .env and fill in real values: cp .env.example .env
PAPERLESS_SECRET_KEY=change-me
PAPERLESS_DB_PASSWORD=change-me
PAPERLESS_ADMIN_PASSWORD=change-me
SEARXNG_SECRET=change-me
$ gitleaks detect --source . --no-git -v
INF scanned ~80837 bytes (80.84 KB) in 49.7ms
INF no leaks found
```
**Deviations:** none. (PAPERLESS_ADMIN_USER and remaining §3 vars present
but not secret-flagged by design — only actual secrets need change-me.)
Commit: `e2bd1c2`

---

## Environment setup (not a plan task, logged for reproducibility)

This machine had the `docker` CLI but no daemon, no Compose v2 plugin, and
no Docker Desktop/Colima/Lima. Installed via Homebrew with user consent:
`brew install colima docker-compose`, wired `cliPluginsExtraDirs` in
`~/.docker/config.json`, `colima start --cpu 4 --memory 8 --disk 60`.
Verified: `docker info` → ServerVersion 29.5.2; `docker compose version`
→ 5.3.1; `docker run --rm hello-world` → succeeds. Also installed
`gitleaks` (8.30.1) via Homebrew for G3 verification.

Working on branch `implement/v0.1.0` (user chose feature branch over
direct-to-main).

## EPIC 2 — Core compose infrastructure

### E2-T1 — Networks & conventions
**Status:** DONE
**AC:** `selfdom` + `selfdom-internal` (`internal: true`) networks defined;
top-level `x-common` anchor with `restart: unless-stopped`, `TZ`, logging
limits (json-file, max-size 10m, max-file 3).
**Verify:**
```
$ docker compose config -q; echo "exit: $?"
exit: 0
```
**Deviations:** none.
Commit: `eb84613`

### E2-T2 — Port & volume contract enforced
**Status:** DONE (convention established; literal grep check re-verified
per-service through E3, full check due at checkpoint β)
**AC:** compose uses only §3 ports; every service mounts under
`${DATA_ROOT}/<service>`; no anonymous volumes.
**Verify:**
```
$ docker compose config -q; echo "exit: $?"
exit: 0
$ docker compose config | grep -E "published"
(none — no services defined yet)
$ docker compose config | grep -A2 "^volumes:"
(no top-level volumes: block)
```
**Deviations:** Plan §5 execution order places E2 *before* E3 (services),
but this task's literal Verify text presupposes services already exist
("compose uses only §3 ports"). Plan §5's own checkpoint α definition —
"empty-but-valid compose boots networks, preflight works" — confirms no
services are expected yet at this point. Resolved by establishing the
contract as an explicit, enforced convention (comment block in
compose.yaml) now, and re-verifying the literal grep-based check against
real services as each E3 task lands, closing it out fully at checkpoint β.
Commit: `c2df723`

### E2-T3 — Preflight script
**Status:** DONE
**AC:** `scripts/preflight.sh` checks Docker >= 24, Compose v2, free RAM,
`.env` exists, `DATA_ROOT`/`MEDIA_ROOT` writable, ports from §3 free (only
for active `COMPOSE_PROFILES`). Clear messages, exit 1 on failure.
**Verify:**
```
$ shellcheck scripts/preflight.sh; echo $?
0
$ mv .env /tmp/env-backup && ./scripts/preflight.sh; echo "exit: $?"
[FAIL] .env not found. Run: cp .env.example .env  (then edit it)
Preflight FAILED — fix the [FAIL] items above before running docker compose up.
exit: 1
$ cp .env.example .env && ./scripts/preflight.sh; echo "exit: $?"
Preflight OK — ready for docker compose up.
exit: 0
```
**Deviations:** macOS `vm_stat`-based free-RAM fallback initially undercounted
available memory (only "Pages free", not reclaimable inactive/speculative
pages) causing false low-RAM failures; fixed to sum all three, matching
how Activity Monitor computes available memory. Linux path (`free -m`
column 7, "available") — the actual target OS per plan — was correct from
the start and unaffected.
Commit: `398bece`
