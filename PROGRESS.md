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

### Image version research (G10 — verified live, not from memory)

All tags below confirmed via Docker Hub API / GitHub Releases API /
`docker manifest inspect` (amd64 + arm64 confirmed for every image):

| Service | Image:Tag |
|---|---|
| FileBrowser | `filebrowser/filebrowser:v2.63.18-s6` (s6 variant needed for PUID/PGID) |
| Jellyfin | `jellyfin/jellyfin:10.11.11` |
| Navidrome | `deluan/navidrome:0.63.2` |
| Paperless-ngx | `ghcr.io/paperless-ngx/paperless-ngx:3.0.0` |
| Paperless DB | `postgres:18.4-alpine` |
| Paperless broker | `valkey/valkey:9.1.1-alpine` (see deviation below) |
| SearXNG | `searxng/searxng:2026.7.22-ef8f6470e` |
| Ollama | `ollama/ollama:0.32.2` |
| Open WebUI | `ghcr.io/open-webui/open-webui:v0.10.2` |
| Homepage | `ghcr.io/gethomepage/homepage:v1.13.2` |
| Portainer CE | `portainer/portainer-ce:2.39.5` |

**Deviation (G10 — follow upstream on conflict):** plan §3 names the
Paperless broker service "paperless-redis" (implying Redis). Upstream
Paperless-ngx's own current official `docker-compose.postgres.yml`
example now uses `valkey/valkey` instead of `redis` — Valkey is the
Linux-Foundation-governed open-source fork of Redis, protocol-compatible,
and avoids Redis Ltd.'s post-7.4 source-available licensing change,
which fits Selfdom's AGPL/open-source-only stance better anyway. Service
name kept as `paperless-redis` for contract/naming continuity; image is
Valkey. `PAPERLESS_REDIS=redis://paperless-redis:6379` still works
unchanged since Valkey speaks the Redis protocol.

**Note:** paperless-ngx v3.0.0 is a fresh major release (published
2026-07-22, one day before this work). Checked release notes for
breaking changes affecting this plan's integration surface (env vars,
DB config, admin bootstrap, OCR config, Docker layout) — none found;
changes are internal (dropped Python 3.10, API v1 removal, pre/post
consume script argument changes, decoupled OCR/archive-file control).
Proceeding with it as the verified current stable release per G10.

## EPIC 3 — Services

### E3-T1 — FileBrowser (port 8081)
**Status:** DONE
**AC:** persists db/config under `${DATA_ROOT}/filebrowser`; serves
`${MEDIA_ROOT}` as browsable root; runs as `PUID:PGID`.
**Verify:**
```
$ curl -fs localhost:8081/health
{"status":"OK"}
$ docker compose ps
selfdom-filebrowser ... Up (healthy) ... 0.0.0.0:8081->80/tcp
$ TOKEN=$(curl -sS -X POST localhost:8081/api/login -d '{"username":"admin","password":"<from logs>"}')
$ curl -H "X-Auth: $TOKEN" -X POST .../api/resources/uploaded.txt --data-binary "uploaded via api"
HTTP:200
$ curl -H "X-Auth: $TOKEN" .../api/raw/uploaded.txt
uploaded via api
$ cat ./media/uploaded.txt   # host-side file, confirms real bind mount
uploaded via api
```
Ownership on `${DATA_ROOT}/filebrowser/{database,config}` confirmed
`1000:1000` matching `PUID`/`PGID` in `.env`.
**Deviations:**
- Used the `-s6` image variant — the plain `filebrowser/filebrowser`
  tag does not support `PUID`/`PGID` (confirmed via docs + empirical
  test); only the LinuxServer.io-based s6 variant does.
- Admin credentials: FileBrowser generates a random admin password on
  first boot and prints it to container logs — there is no env var to
  set a fixed default on this variant. This is upstream's actual
  documented behavior, not a gap; `docs/INSTALL.md` (E6) will document
  retrieval via `docker compose logs filebrowser | grep 'randomly
  generated'`.
- Found and fixed a real bug in the E2-T1 `x-common` anchor during this
  task: YAML merge keys are shallow, so a service's own `environment:`
  block silently replaced (not merged with) `x-common`'s `environment:
  {TZ}`, losing TZ for every service that sets its own env vars (i.e.
  nearly all of them). Verified with a throwaway compose file before
  fixing. `x-common` no longer carries `environment:`; every service
  sets `TZ` itself. Commit `fa53590` (separate fix commit, before the
  FileBrowser feature commit).
Commit: `e7f2487` (feature), `fa53590` (x-common fix)

### E3-T2 — Jellyfin (port 8096)
**Status:** DONE
**AC:** `${MEDIA_ROOT}/movies` and `${MEDIA_ROOT}/tv` mounted read-only;
config under `${DATA_ROOT}/jellyfin`; hardware acceleration NOT enabled
by default.
**Verify:**
```
$ curl -fs localhost:8096/health
Healthy
$ # Startup wizard via API (Startup/User, Startup/Configuration,
$ # Startup/RemoteAccess, Startup/Complete) all 204
$ # Library scan: added Movies library at /media/movies, waited 15s
$ curl .../Items?Recursive=true&IncludeItemTypes=Movie
TotalRecordCount: 1
- sample-movie
$ docker exec selfdom-jellyfin touch /media/movies/should-fail.txt
touch: cannot touch '...': Read-only file system   # ro mount confirmed
```
**Deviations:** none functionally. Debugging note (not a code issue):
lost significant time to two testing-only mistakes — shell variables
(`$TOKEN`) don't persist across separate Bash tool invocations, each is
a fresh subprocess; and `/Library/VirtualFolders` takes `name`/
`collectionType`/`paths` as query params, not a JSON body, per the
live OpenAPI spec at `/api-docs/openapi.json`.
Commit: `e551294`

### E3-T3 — Navidrome (port 4533)
**Status:** DONE
**AC:** `${MEDIA_ROOT}/music` read-only; data under
`${DATA_ROOT}/navidrome`; `ND_SCANSCHEDULE=1h`.
**Verify:**
```
$ curl -fs localhost:4533/ping; echo
.                     # HTTP 200, body is "." — Navidrome's actual
                      # ping response, not literal "ok" text; curl -f
                      # succeeding is what "returns ok" means here
$ curl -X POST .../auth/createAdmin -d '{"username":"admin",...}'
HTTP 200, admin created
$ curl .../rest/search3.view?query=Sample...
songs found: ['Sample Song']   # auto-scanned on startup, no manual
                                # trigger needed — indexed a real mp3
                                # (generated via ffmpeg, ID3-tagged)
$ docker exec selfdom-navidrome touch /music/should-fail.txt
Read-only file system   # ro mount confirmed
```
**Deviations:** `/ping` body is literally `.`, not the string "ok" —
noted above, functionally equivalent (successful ping).
Commit: `998c324`

### E3-T4 — Paperless-ngx + Redis + Postgres (port 8000)
**Status:** DONE
**AC:** redis+postgres on `selfdom-internal` only; `depends_on:
service_healthy`; consume dir `${DATA_ROOT}/paperless/consume`; admin
auto-created from `.env`; OCR language configurable, default `eng`.
**Verify:**
```
$ docker compose up -d paperless-redis paperless-db paperless
paperless-db Healthy, paperless-redis Healthy   (before paperless starts —
                                                  depends_on:service_healthy confirmed)
$ curl -fs localhost:8000; echo $?     # 302, curl -f treats as success
0
$ docker compose port paperless-db 5432
invalid IP:0        # Compose's not-published marker, see deviation below
$ (exec 3<>/dev/tcp/127.0.0.1/5432)    # confirms host port genuinely closed
no such file or directory
$ docker exec selfdom-paperless python3 manage.py shell -c \
    "from django.contrib.auth.models import User; print(User.objects.filter(username='admin').exists())"
True
$ # dropped a hand-built valid PDF into consume/, restarted (see deviation),
$ curl -u admin:*** localhost:8000/api/documents/
{"count":1,"results":[{"title":"sample","id":1,...}]}
```
**Deviations:**
- **G10 upstream conflict (documented above under "Image version
  research"):** broker is Valkey, not Redis, per upstream's own current
  reference compose.
- `docker compose port paperless-db 5432` prints `invalid IP:0`, not
  literally nothing — this is Compose v2's marker for "no mapping
  exists," confirmed by comparing against a real published port
  (`0.0.0.0:8000` for the webserver) and by the host port being
  genuinely unreachable. Substance of the AC (not published) holds.
- **Real finding, not a compose bug:** a file dropped into `consume/`
  while the container was already running was never picked up by
  inotify — a well-known limitation of virtiofs-backed bind mounts
  (Colima/Docker Desktop on macOS; not expected on the plan's native
  Ubuntu 24.04 target with ext4). Confirmed via upstream docs that
  `PAPERLESS_CONSUMER_POLLING_INTERVAL` is the documented fix for
  exactly this class of filesystem (NFS/SMB/virtiofs). Not added to
  `compose.yaml` by default (native inotify is correct and more
  efficient on the real target, no need to pay a polling-interval
  latency cost by default) — will document as a `docs/
  TROUBLESHOOTING.md` (E6) entry for anyone deploying on a
  network/virtual filesystem. Verified the ingestion pipeline itself
  works correctly by restarting with the file already present
  (caught by Paperless's own startup "process existing files" scan):
  OCR'd and appeared via the API within seconds.
- Also rediscovered the `$status` zsh-reserved-variable footgun from
  E3-T2 debugging (unrelated to compose, pure test-harness friction).
Commit: `1082a16`

### E3-T5 — SearXNG (port 8888)
**Status:** DONE
**AC:** `SEARXNG_SECRET` from `.env`; shipped
`config/searxng/settings.yml` with sane defaults; limiter enabled.
**Verify:**
```
$ curl -fs "localhost:8888/search?q=test&format=json"
HTTP:200, number_of_results field null but results count: 31, first: "Test"
$ docker exec selfdom-searxng grep -A3 '^server:' /etc/searxng/settings.yml
limiter: true
$ docker exec selfdom-searxng sh -c 'echo $SEARXNG_SECRET'
change-me   # (test value; confirms env var passthrough wiring works)
```
**Deviations:** upstream's default template ships `search.formats:
[html]` only — added `json` explicitly since the plan's own Verify
command requires `format=json`. `secret_key` stays as the literal
placeholder text on disk even after `SEARXNG_SECRET` is set — this is
upstream's documented, intentional behavior (env var overrides the
loaded config in memory at startup, the file itself is never rewritten),
not a wiring bug; confirmed by checking the env var is present in the
running container.
Commit: `61144a5`

### E3-T6 — Ollama + Open WebUI (WebUI port 3000, profile `ai`)
**Status:** DONE
**AC:** both guarded by `profiles: ["ai"]`; Ollama internal-only, model
store under `${DATA_ROOT}/ollama`; `OLLAMA_BASE_URL=http://ollama:11434`;
WebUI data under `${DATA_ROOT}/open-webui`; GPU optional; telemetry
disabled.
**Verify:**
```
$ docker compose exec ollama ollama pull qwen2.5:0.5b
success
$ # chat completion via Open WebUI API:
{"model":"qwen2.5:0.5b","choices":[{"message":{"role":"assistant","content":"OK"}}],...}
$ docker inspect selfdom-ollama --format '{{json .NetworkSettings.Ports}}'
{"11434/tcp":null}
```
**Deviations (two real findings, both required fixes to satisfy this
task's own AC/Verify — not scope creep):**
1. **G4 vs. this task's own Verify, genuine plan-internal conflict:**
   `selfdom-internal` has `internal: true`, which blocks ALL outbound
   traffic by Docker design (confirmed empirically: `nslookup` from a
   throwaway container on a fresh `--internal` test network returned
   `SERVFAIL`; the same lookup succeeded instantly on a normal bridge
   network). Placing Ollama on `selfdom-internal` alone — as G4's literal
   text and plan §3 say — makes `ollama pull` permanently impossible,
   directly contradicting E3-T6's own explicit Verify command. Did not
   weaken the Verify or silently change the §3 contract; instead
   resolved by attaching Ollama to *both* `selfdom` and
   `selfdom-internal`. G4's actual security intent — never reachable
   from the LAN/host — comes entirely from omitting a `ports:` mapping,
   not from network `internal:true` membership; confirmed this holds by
   checking `docker inspect .NetworkSettings.Ports` (`null`) after the
   change. **This is a judgment call on an internal plan contradiction,
   not a document-hierarchy case from the conflict-resolution rules —
   flagging for explicit sign-off in the checkpoint report.**
2. Host-side `curl localhost:11434` initially returned `200 "Ollama is
   running"` — traced to a **pre-existing native `Ollama.app` already
   running on this Mac** (`lsof`/`ps` confirmed, `/Applications/Ollama.app`,
   listening on `127.0.0.1:11434` outside Docker entirely), not a
   port-publishing leak. Verified the container itself publishes
   nothing via `docker compose port` (`invalid IP:0`) and `docker
   inspect` (`{"11434/tcp":null}`), plus a positive control confirming
   the service **is** reachable from a container on `selfdom-internal`.
3. Open WebUI's healthcheck used `wget`, which doesn't exist in this
   image (only `curl` does — confirmed via `docker exec ... which wget
   curl`); fixed before commit. Also bumped `start_period` to 60s — the
   image downloads a sentence-transformers embedding model from
   Hugging Face on first boot, which takes real time.
Commit: `2b962de`

### E3-T7 — Dashboard (Homepage, port 8080)
**Status:** DONE
**AC:** `gethomepage/homepage` pinned; shipped `config/homepage/` lists
all services with correct links/icons; reads no secrets.
**Verify:**
```
$ curl -fs localhost:8080 -o /dev/null -w "HTTP:%{http_code}\n"
HTTP:200
$ curl -s localhost:8080/api/services
[{"name":"Files & Media","services":[{"name":"FileBrowser","href":"http://localhost:8081",...
 ... all 7 default services + Portainer, hrefs matching §3 ports exactly]
```
**Deviations:**
- **Real functional bug caught in testing:** Homepage v1.0+ validates
  the request `Host` header and only allowlists `localhost`/`127.0.0.1`
  on the container's *internal* port (3000) by default. Our published
  host port is 8080, so with no fix the dashboard returned HTTP 200 but
  silently served placeholder "My First Service" content instead of our
  real `services.yaml` — would have passed a naive `curl -fs` check
  while being functionally broken. Fixed by adding
  `HOMEPAGE_ALLOWED_HOSTS` (new var, not in plan §3's minimum list, but
  necessary — LAN access from other devices is a first-class use case
  here) to `.env.example`; confirmed fixed via `/api/services` returning
  real data.
- Homepage needs write access to its own config dir (writes `logs/`,
  auto-creates `kubernetes.yaml`/`docker.yaml` if missing) — tried a
  read-only mount first since `config/` is meant to be static
  repo-shipped content per plan §3, but that throws `ENOENT` on
  startup. Kept the mount read-write; gitignored the runtime-written
  paths instead.
Commit: `2cef941`

### E3-T8 — Portainer CE (optional, profile `management`, port 9443)
**Status:** DONE
**AC:** guarded by `profiles: ["management"]`; publishes 9443 only;
mounts `docker.sock`; analytics disabled and documented;
`docs/CONFIGURATION.md` carries the docker.sock warning.
**Verify:**
```
$ docker compose up -d      # default (.env COMPOSE_PROFILES=ai)
10 services started, no portainer container
$ COMPOSE_PROFILES=ai,management docker compose up -d
selfdom-portainer ... Up (healthy)
$ curl -kfs https://localhost:9443 -o /dev/null -w "HTTP:%{http_code}\n"
HTTP:200
$ docker compose --profile management config   # portainer block
ports: [{mode: ingress, target: 9443, published: "9443"}]   # no 8000
```
**Deviations:** the plain `portainer/portainer-ce:2.39.5` image ships
no shell at all (inspected the exported filesystem — only the static
binary, SSL certs, and web assets; no `/bin`, no `sh`), making a
compose `healthcheck:` (G5) technically impossible. Switched to the
`-alpine` variant (same Portainer CE, confirmed multi-arch) which
ships `sh`+`wget`. `docs/CONFIGURATION.md`'s docker.sock warning is a
forward reference — will be written in E6-T2, tracked here so it
isn't dropped.
Commit: `2cc3082`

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

### E2-T2 — Port & volume contract enforced — CLOSED OUT at checkpoint β
**Status:** DONE. Final full-stack check after all of E3:
```
$ docker compose config -q
GLOBAL GATE: PASSES
$ docker compose config | grep published | sort -u
3000 4533 8000 8080 8081 8096 8888   # exactly the §3 default-profile set
$ docker compose --profile management config | grep published | sort -u
4533 8000 8080 8081 8096 8888 9443   # 9443 added, 8000 edge-agent absent
$ docker compose config | grep -c '^volumes:'
0   # no anonymous-volume block anywhere
```
Original entry below (convention established at E2, before services
existed):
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

## EPIC 4 — Operations scripts

### E4-T1 — `scripts/backup.sh`
**Status:** DONE
**AC:** stops stack, tars `${DATA_ROOT}` to `selfdom-backup-YYYY-MM-DD.tar.gz`,
restarts stack; `--output-dir` flag; excludes ollama model blobs by default
(`--full` to include — models re-pullable); prints daily cron line on success.
**Verify:**
```
$ shellcheck scripts/backup.sh; echo $?
0
$ ./scripts/backup.sh --output-dir "$PWD/backups"
Stopping stack for a consistent snapshot...
Archiving .../data -> .../backups/selfdom-backup-2026-07-23.tar.gz ...
Backup complete: ... (865M)
Note: Ollama model blobs were excluded ...
30 3 * * * cd /Users/dyzio/Projects/selfdom && ./scripts/backup.sh ... >> backup.log 2>&1
Restarting stack...
SCRIPT EXIT: 0
$ tar -tzf backups/selfdom-backup-2026-07-23.tar.gz | grep -c '^\./paperless/'
1867
$ tar -tzf ... | grep 'originals/0000001.pdf'
./paperless/media/documents/originals/0000001.pdf
$ tar -tzf ... | grep -c 'ollama/models'
0            # excluded by default; re-run with --full → 3 entries present
$ docker compose ps --format '{{.Name}} {{.Health}}' | sort
all 10 containers healthy   # stack restarted and healthy after backup
```
Re-run (idempotency): same-day archive atomically overwritten
(`.partial` + `mv`), exit 0.
**Deviations:**
- **Pre-existing latent bug found while bringing the stack up for this
  task's verify:** Navidrome's healthcheck used `curl`, but the
  `deluan/navidrome` image ships only busybox `wget` — the container
  could never report healthy. E3-T3's pasted verification curled from
  the *host* (which works), so the container-internal check was never
  actually observed passing. Fixed to `wget -qO-` in a separate
  `fix:` commit before this task's feature commit (same precedent as
  `fa53590`). Commit: `7242ace`.
- Stack restart after backup runs via an EXIT trap, so a failed tar
  still restarts services; stack is only restarted if it was running
  when the script began (idempotent on a cold host).
- Script comment notes sudo may be needed on native Linux (container
  uids like 999 own e.g. Postgres files); on this macOS/virtiofs host
  everything is host-user-owned so the run needed no sudo.
Commit: `0c9812e` (feature), `7242ace` (navidrome fix)

### E4-T2 — `scripts/restore.sh`
**Status:** DONE
**AC:** takes archive path; refuses to overwrite non-empty `DATA_ROOT`
without `--force`; restores and starts stack.
**Verify:**
```
$ shellcheck scripts/restore.sh; echo $?
0
$ ./scripts/restore.sh backups/selfdom-backup-2026-07-23.tar.gz   # data/ populated
ERROR: DATA_ROOT=/Users/dyzio/Projects/selfdom/data is not empty — refusing to overwrite.
       Re-run with --force to extract over the existing data.
exit: 1
$ # clean-host simulation: docker compose stop && mv data data.pre-restore
$ ./scripts/restore.sh backups/selfdom-backup-2026-07-23.tar.gz
Stopping stack before restore...
Restoring backups/selfdom-backup-2026-07-23.tar.gz -> .../data ...
Starting stack...
Restore complete.
$ curl -su admin:*** localhost:8000/api/documents/ | python3 -c ...
count: 1 titles: ['sample']    # the E3-T4 document, present after restore
$ docker compose ps --format '{{.Name}} {{.Health}}' | sort
all 10 containers healthy
```
**Deviations:** `--force` extracts over existing files but never deletes
anything (G7 — restore must not destroy data even when forced); a truly
clean restore is achieved by pointing `DATA_ROOT` at an empty dir, which
is the documented "clean host" path anyway. Archive readability is
validated (`tar -tzf`) before the stack is touched.
Commit: `e3c7dd8`

### E4-T3 — `scripts/smoke-test.sh`
**Status:** DONE
**AC:** waits for all healthchecks (timeout 300s), curls every §3
verification endpoint (skipping inactive-profile services), prints
per-service PASS/FAIL table + total idle RAM from `docker stats
--no-stream`, exit 0 only if all active-profile checks pass.
**Verify:**
```
$ shellcheck scripts/smoke-test.sh; echo $?
0
$ SMOKE_SKIP_MODEL=1 ./scripts/smoke-test.sh
All services healthy.
filebrowser  PASS  http://localhost:8081/health     (…all 10 rows PASS…)
portainer    SKIP  profile 'management' inactive
INFO: total container RAM (docker stats --no-stream): 1612 MiB
SMOKE TEST PASSED — all active-profile checks green.
SMOKE EXIT: 0
$ docker compose stop navidrome && SMOKE_SKIP_MODEL=1 SMOKE_TIMEOUT=20 ./scripts/smoke-test.sh
Timed out waiting for: navidrome
navidrome  FAIL  container exited/ (not running+healthy)
SMOKE TEST FAILED — 1 check(s) failed: navidrome
SMOKE EXIT: 1
$ ./scripts/smoke-test.sh            # default path, no model present
ollama  PASS  pulled qwen2.5:0.5b    # exercises the full model path
$ COMPOSE_PROFILES="" ./scripts/smoke-test.sh
ollama SKIP / open-webui SKIP (profile 'ai' inactive) → PASSED
```
**Deviations:**
- Added `SMOKE_TIMEOUT` env override (default stays 300 per AC) so the
  deliberate-failure verification doesn't burn 5 idle minutes; CI uses
  the default.
- `SMOKE_SKIP_MODEL=1` (planned in E5-T2's AC, implemented here since
  this is the script's birth): skips only the model-availability/pull
  check; `ollama list` liveness is still verified. Default (local) path
  pulls `qwen2.5:0.5b` if no model is present — exercised live above.
- `paperless-db`/`paperless-redis` have no host endpoint by design (G4);
  their row asserts container health instead of a curl.
- Shell-env `COMPOSE_PROFILES` deliberately wins over `.env` (matches
  compose's own precedence), verified with the core-mode run above.
Commit: `6311fd8`

## EPIC 5 — CI/CD

**Scope honesty for the whole epic:** no pushes to any remote were made in
this session, so **no real GitHub Actions run has been observed** — "CI
green on main" remains UNVERIFIED until someone pushes. What *was*
verified locally: workflow YAML validity (`actionlint` 1.7.7, zero
findings), and every step's equivalent shell command executed for real on
this host with pasted output below.

### E5-T1 — GitHub Actions: static checks
**Status:** DONE (locally verified; real Actions run pending push)
**AC:** workflow on PR + main: `docker compose config -q` (with
`.env.example` as env), shellcheck on `scripts/*.sh`, gitleaks, markdown
link check; grep step failing CI on `:latest` (G2 automated).
**Verify (local equivalents of each step):**
```
$ docker run --rm -v "$PWD":/repo -w /repo rhysd/actionlint:1.7.7; echo $?
0                                    # workflow parses clean
$ grep -nE 'image:.*:latest' compose.yaml || echo "no :latest (good)"
no :latest (good)
$ sed 's|jellyfin:10.11.11|jellyfin:latest|' compose.yaml > /tmp-scratch/...
$ grep -nE 'image:.*:latest' <that file>
53:    image: jellyfin/jellyfin:latest    # guard correctly FAILS
$ docker compose --env-file .env.example config -q && echo OK
OK
$ shellcheck scripts/*.sh && echo OK
OK
$ gitleaks detect --source .
34 commits scanned. no leaks found
$ docker run ... lycheeverse/lychee:sha-15f3ba2 <same args as workflow>
23 Total ... 22 OK ... 0 Errors ... 1 Excluded
```
**Deviations:**
- Action versions verified live via GitHub API (G10):
  `actions/checkout@v7.0.1`, `gitleaks/gitleaks-action@v3.0.0`,
  `lycheeverse/lychee-action@v2.9.0` — all current latest releases,
  pinned to exact tags.
- Link checker scans `./*.md` + `./docs/**/*.md` (not `./**/*.md`) —
  a bare recursive glob swept up untracked `data/` runtime files during
  local testing; CI checkouts wouldn't have them but the tracked-docs
  scope is the AC's actual intent and is deterministic.
- `docs.paperless-ngx.com` serves HTTP 403 to any non-browser client
  (CDN bot protection, confirmed via curl with and without a browser
  UA) — excluded by URL rather than accepting 403 globally.
- **Real README bug found by the link checker:** the Self-Hosted badge
  was `[![...](...)]()` — empty link target. Fixed as a separate
  `fix(readme)` commit `9e418e9`.
- The `:latest`-in-a-test-branch verification was done against a sed'd
  copy of compose.yaml (guard step's exact grep, pasted above) instead
  of a throwaway branch — same evidence, no branch litter.
Commit: `26664ee` (workflow), `9e418e9` (README fix)

### E5-T2 — GitHub Actions: smoke test
**Status:** DONE (locally verified; real Actions run + artifact pending push)
**AC:** job boots the full stack on ubuntu-latest (model pull skipped via
`SMOKE_SKIP_MODEL=1`), runs `smoke-test.sh`, uploads `docker compose logs`
as artifact on failure.
**Verify (full local simulation of the job, fresh clone + generated secrets):**
```
$ docker compose down            # plain down — frees ports, data untouched (G7)
$ git clone . /Users/dyzio/Projects/selfdom-ci-sim && cd selfdom-ci-sim
$ cp .env.example .env && sed …  # exact workflow prep: openssl-generated
                                 # secrets, DATA_ROOT/MEDIA_ROOT under clone
$ docker compose up -d && SMOKE_SKIP_MODEL=1 ./scripts/smoke-test.sh
All services healthy.  … all 10 PASS, portainer SKIP …
INFO: total container RAM (docker stats --no-stream): 1825 MiB
SMOKE TEST PASSED — all active-profile checks green.
CI-SIM SMOKE EXIT: 0             # cold boot, empty data dir, like a runner
$ docker compose stop searxng && SMOKE_SKIP_MODEL=1 SMOKE_TIMEOUT=20 ./scripts/smoke-test.sh
smoke exit on forced failure: 1
$ docker compose logs --no-color > compose-logs.txt && wc -l compose-logs.txt
871 compose-logs.txt (107K)      # the artifact content, non-empty
$ docker run … rhysd/actionlint:1.7.7; echo $?
0
```
Cleanup: sim clone `docker compose down`, dir removed, main stack
restarted — all 10 containers healthy again.
**Deviations:**
- Workflow generates real throwaway secrets with openssl before boot —
  paperless-ngx v3.0.0 crash-loops on the literal `change-me`
  placeholder, so plain `cp .env.example .env` (as E5-T1's config check
  uses) is not bootable. AC's spirit (stack boots on a runner) requires
  this; documented in the workflow itself.
- "Artifact present on a forced failure" verified as: failure path
  produces the exact file the upload step ships (pasted above). The
  `actions/upload-artifact@v7.0.1` step itself (version verified live
  via GitHub API) cannot execute outside real Actions.
- Local sim used BSD `sed -i ''` where the workflow uses GNU `sed -i`
  (runner is Linux) — command bodies otherwise identical.
Commit: `9261802`

### E5-T3 — arm64 verification
**Status:** DONE
**AC:** image-manifest check — script listing each image; `docker manifest
inspect` contains `arm64` for every pinned image (option A of the AC;
no Pi5 hardware in this environment).
**Verify:**
```
$ shellcheck scripts/verify-arm64.sh && echo OK
OK
$ ./scripts/verify-arm64.sh
[ OK ] filebrowser/filebrowser:v2.63.18-s6 — amd64 + arm64 published
[ OK ] jellyfin/jellyfin:10.11.11 — amd64 + arm64 published
[ OK ] deluan/navidrome:0.63.2 — amd64 + arm64 published
[ OK ] valkey/valkey:9.1.1-alpine — amd64 + arm64 published
[ OK ] postgres:18.4-alpine — amd64 + arm64 published
[ OK ] ghcr.io/paperless-ngx/paperless-ngx:3.0.0 — amd64 + arm64 published
[ OK ] searxng/searxng:2026.7.22-ef8f6470e — amd64 + arm64 published
[ OK ] ollama/ollama:0.32.2 — amd64 + arm64 published
[ OK ] ghcr.io/open-webui/open-webui:v0.10.2 — amd64 + arm64 published
[ OK ] ghcr.io/gethomepage/homepage:v1.13.2 — amd64 + arm64 published
[ OK ] portainer/portainer-ce:2.39.5-alpine — amd64 + arm64 published
All 11 pinned images publish amd64 + arm64.
EXIT: 0
$ # failure path: sandboxed compose.yaml pinning amd64-only mysql:5.5
[FAIL] mysql:5.5 — missing manifest(s): arm64
EXIT: 1
```
**Deviations:**
- Script checks **amd64 as well as** arm64 (AC asks only arm64) — v0.1.0
  claims both architectures, and the extra grep costs nothing.
- Images are re-verified live against the registries (fresh `docker
  manifest inspect` per image, nothing pulled), not trusted from the
  E1–E3 research table — same result: all 11 dual-arch.
- Added as a CI job (`arm64-manifests`) so the check runs on every PR,
  not just at release time.
Commit: `596ca79`

## EPIC 6 — Documentation

**Testing approach for the whole epic:** every command in every doc below
was run for real against a live stack while writing it — not just
proofread. A clean-directory INSTALL.md walkthrough was done by pointing
`.env`'s `DATA_ROOT`/`MEDIA_ROOT` at a throwaway directory outside the repo
(`~/selfdom-clean-test`, not `/tmp` — virtiofs doesn't share `/tmp` into the
Colima VM), running every documented step verbatim, then restoring the
original `.env`/stack afterward. Link-checked with the exact CI invocation
(`docker run lycheeverse/lychee:sha-15f3ba2` with the same args as
`.github/workflows/ci.yml`) against `./*.md ./docs/**/*.md`.

### E6-T1 — `docs/INSTALL.md`
**Status:** DONE
**AC:** prerequisites, step-by-step, first-login creds per service, first
AI model pull.
**Verify:**
```
$ cp .env.example .env   # then: DATA_ROOT/MEDIA_ROOT -> clean throwaway dir,
                          # TZ, real secrets via `openssl rand -hex 32/16`
$ ./scripts/preflight.sh
Preflight OK — ready for docker compose up.
$ mkdir -p $MEDIA_ROOT/{movies,tv,music} && docker compose up -d
$ SMOKE_TIMEOUT=180 ./scripts/smoke-test.sh
All services healthy. ... 10/10 PASS, ollama PASS "pulled qwen2.5:0.5b"
SMOKE TEST PASSED
$ docker compose logs filebrowser | grep 'randomly generated'
User 'admin' initialized with randomly generated password: <redacted-16-char-string>
$ docker compose exec ollama ollama pull llama3.2   # README's documented model
success (2.0 GB, ~42s)
$ # signup via Open WebUI API (first account -> admin), then chat completion
{"...,"message":{"role":"assistant","content":"OK"}}   # full offline round-trip
$ source .env && curl -X POST localhost:8000/api/token/ -d '{"username":"...","password":"..."}'
{"token":"f0458155..."}   # .env admin creds work
```
**Deviations:** none from plan AC. Documents both `llama3.2` (matches
README's already-published quick-start promise) and `qwen2.5:0.5b` (what
CI/smoke-test actually uses, for RAM-constrained hosts) as first-model
options, rather than picking only one — avoids contradicting README while
staying honest about what's cheapest to test with.
Commit: `docs: add docs/INSTALL.md`

### E6-T2 — `docs/CONFIGURATION.md`
**Status:** DONE
**AC:** every `.env` var; Compose profiles (`ai` default, core mode,
`management` + docker.sock warning); telemetry switches per service (G13);
optional GPU for Ollama, HW-accel for Jellyfin, OCR languages.
**Verify:**
```
$ diff <(grep -oE '^[A-Z_]+=' .env.example | tr -d '=') \
       <(grep -oE '^\| `[A-Z_]+`' docs/CONFIGURATION.md | grep -oE '[A-Z_]+')
(empty — all 13 .env.example vars documented, none invented)
$ grep -c 'root-equivalent host access' docs/CONFIGURATION.md
1   # explicit docker.sock warning present (BRD NFR-S5, forward-referenced
    # at E3-T8)
$ grep -A2 'ANONYMIZED_TELEMETRY\|SCARF_NO_ANALYTICS\|no-analytics' docs/CONFIGURATION.md
(all 4 G13 switches listed with exact compose.yaml location)
```
Live-verified the two forward-referenced facts before writing them: Ollama
GPU opt-in points at `https://github.com/ollama/ollama/blob/main/docs/gpu.mdx`
(confirmed 200, not the stale `docker.md` path which 404s — upstream
renamed its docs to `.mdx`); Jellyfin hardware-acceleration doc link
confirmed reachable.
**Deviations:** none from plan AC.
Commit: `docs: add docs/CONFIGURATION.md`

### E6-T3 — `docs/BACKUP.md`
**Status:** DONE
**AC:** backup/restore walkthrough, what's excluded, migration to new host.
**Verify (full backup -> restore -> simulated migration, live):**
```
$ ./scripts/backup.sh --output-dir ~/selfdom-clean-test/backups
Backup complete: .../selfdom-backup-2026-07-23.tar.gz (817M)
$ ./scripts/restore.sh <archive>          # non-empty DATA_ROOT
ERROR: ... is not empty — refusing to overwrite.
$ # pointed DATA_ROOT at a fresh empty dir (~/selfdom-migrated-host) to
$ # simulate "new host", restored:
$ ./scripts/restore.sh <archive>
Restore complete.
$ curl -X POST localhost:8081/api/login -d '{"username":"admin","password":"<reset pw>"}'
HTTP 200   # FileBrowser credentials survived migration
$ docker compose exec ollama ollama list
(empty)    # confirms --full was NOT used and models were correctly excluded
$ curl -u admin:*** localhost:8000/api/documents/
{"count":0,...}   # paperless survived with correct .env-sourced admin creds
```
**Real finding while writing this doc:** `scripts/backup.sh` archives
`DATA_ROOT` only — it does **not** back up `.env` (lives at repo root) or
`MEDIA_ROOT` (deliberately out of scope — media libraries are typically
much larger and usually backed up by other means). Neither omission is a
bug, but neither was previously documented anywhere; `docs/BACKUP.md` now
calls both out explicitly under "What's backed up — and what isn't" so a
migration doesn't silently lose secrets or media.
Commit: `docs: add docs/BACKUP.md`

### E6-T4 — `docs/TROUBLESHOOTING.md`
**Status:** DONE
**AC:** top 10 failure modes (port in use, permissions/PUID, low RAM +
ollama, healthcheck timeouts) with fixes.
**Verify (each fix's commands actually run, not just plausible-looking):**
```
$ sed -i '' "s|PAPERLESS_SECRET_KEY=.*|PAPERLESS_SECRET_KEY=change-me|" .env
$ docker compose up -d paperless && docker compose logs paperless | grep ImproperlyConfigured
django.core.exceptions.ImproperlyConfigured: PAPERLESS_SECRET_KEY is not set or is the default 'change-me' value...
$ docker compose stop filebrowser && docker compose run --rm --entrypoint sh \
    filebrowser -c "filebrowser -d /database/filebrowser.db users update admin --password newpassword123"
$ docker compose start filebrowser && curl -X POST localhost:8081/api/login -d '...newpassword123...'
HTTP 200   # password-reset fix verified working
$ curl localhost:8080/api/services -H "Host: evil.example:8080"
{"error":"Host validation failed. See logs for more details."}   # HOMEPAGE_ALLOWED_HOSTS repro confirmed
$ docker compose exec paperless python3 -c "...; print([a for a in dir(settings) if 'POLL' in a])"
CONSUMER_POLLING_INTERVAL   # confirms PAPERLESS_CONSUMER_POLLING_INTERVAL is real, matches E3-T4 note
```
Restored `PAPERLESS_SECRET_KEY` to its real value and confirmed `paperless`
healthy again before moving on (see epic wrap-up below).
**Deviations:** none from plan AC. Homepage's actual failure mode when
tested live is slightly more specific than PROGRESS's E3-T7 note
("`/api/services` returns a JSON `Host validation failed` error rather than
literally swapping in different HTML") — documented the more precise,
directly-observed behavior rather than the shorthand from E3-T7.
Commit: `docs: add docs/TROUBLESHOOTING.md`

### Epic 6 wrap-up
Full stack confirmed healthy and `.env` restored to its pre-epic state
after all live testing:
```
$ docker compose ps --format '{{.Name}} {{.Status}}'
all 10 containers Up ... (healthy)
$ docker compose config -q; echo $?
0
$ docker run --rm -v "$PWD":/input -w /input lycheeverse/lychee:sha-15f3ba2 \
    --no-progress --exclude-all-private --exclude 'docs\.paperless-ngx\.com' \
    --accept '100..=103,200..=299,302,429' './*.md' './docs/**/*.md'
55 Total, 44 OK, 0 Errors, 11 Excluded, 1 Redirect
$ shellcheck scripts/*.sh; echo $?
0
$ gitleaks detect --source .   # git-tracked history only
41 commits scanned, no leaks found
```
Throwaway test directories (`~/selfdom-clean-test`, `~/selfdom-migrated-host`)
removed after use; nothing under those paths was ever git-tracked.

## EPIC 7 — Release v0.1.0

### E7-T1 — Release prep: Global Definition of Done (plan §2)

**Status:** DONE (all items real-evidence-verified; two items carry an
explicit, honest caveat instead of a false "fully verified" claim — see
inline). No `git tag` created and nothing pushed — tagging/pushing/GitHub
Release creation is an explicit human-confirmed step outside this task's
scope.

**Scope honesty up front:** this machine is Apple Silicon macOS running
the stack under Colima (a real Linux VM, arm64) — not a literal fresh
Ubuntu 24.04 install, and no push to a remote has ever happened in this
project, so no real GitHub Actions run has ever been observed. Both
caveats are called out explicitly below rather than glossed over.

---

**[x] 1. Fresh clone → `cp .env.example .env` → `docker compose up -d` →
all services healthy within 5 min.**

Not a literal fresh Ubuntu 24.04 VM (none available in this environment)
— done as the closest honest equivalent: full teardown (`docker compose
down`, never `-v`), wiped the local gitignored `DATA_ROOT` scratch dir
(`data/`, not real user data), fresh `.env` from `.env.example` with real
generated secrets (Paperless v3 refuses literal `change-me`), fresh boot,
timed to all-healthy. This also happens to be real arm64 execution
evidence (not just `docker manifest inspect`), cited again under item 9.

```
$ rm -rf data/*
$ cp .env.example .env
$ openssl rand -hex 32/16 -> PAPERLESS_SECRET_KEY / PAPERLESS_DB_PASSWORD /
  PAPERLESS_ADMIN_PASSWORD; openssl rand -hex 32 -> SEARXNG_SECRET
$ ./scripts/preflight.sh
Preflight OK — ready for docker compose up.
$ docker compose up -d
BOOT_START: 2026-07-23T02:56:51Z
...
ALL_HEALTHY at 2026-07-23T02:57:29Z, elapsed=38s
selfdom-filebrowser Up (healthy)      selfdom-homepage Up (healthy)
selfdom-jellyfin Up (healthy)         selfdom-navidrome Up (healthy)
selfdom-ollama Up (healthy)           selfdom-open-webui Up (healthy)
selfdom-paperless Up (healthy)        selfdom-paperless-db Up (healthy)
selfdom-paperless-redis Up (healthy)  selfdom-searxng Up (healthy)
```
38s to all 10 containers healthy (well under 5 min). Repeated several
more times later in this session (post-backup/restore, core-mode boot,
final full-stack boot) — 21s, 22s, 22s — consistently fast, not a fluke.

---

**[x] 2. Idle RAM (10 min after boot, no LLM loaded, `docker stats
--no-stream`): full stack < 3.5 GB; core mode < 2 GB.**

The first attempt at the full-stack reading was invalidated and redone:
the background 10-minute timer started right after a clean boot, but an
`ollama pull` + Open WebUI chat round-trip (item 4 below) was run
*during* that same window, so the model was still resident in memory at
the 10-minute mark (`ollama ps` showed `qwen2.5:0.5b` loaded, "4 minutes
from now" until unload) — not a valid "no LLM loaded" reading. A second
attempt was also invalidated mid-run when the backup/restore test (item
6) stopped and restarted the stack partway through its 10-minute window.
Redone a third time, full-stack only, with zero Ollama interaction and
zero stack disturbance for the entire 10-minute window:

```
FULL STACK (ai profile, default):
$ docker compose down && docker compose up -d
all 10 healthy in 22s
$ date -u; sleep 600; date -u   # 10 min, completely untouched
2026-07-23T03:27:16Z -> 2026-07-23T03:37:16Z
$ docker compose exec -T ollama ollama list
NAME   ID   SIZE   MODIFIED
(empty — confirms no model pulled/loaded during the window)
$ docker compose exec -T ollama ollama ps
(empty — confirms nothing resident in memory)
$ docker stats --no-stream
CONTAINER                 MEM USAGE
selfdom-paperless          546.1MiB
selfdom-open-webui         685.5MiB
selfdom-paperless-db        31.41MiB
selfdom-navidrome           12.05MiB
selfdom-filebrowser         12.09MiB
selfdom-homepage            84.57MiB
selfdom-jellyfin            128.1MiB
selfdom-paperless-redis      4.051MiB
selfdom-searxng             108.9MiB
selfdom-ollama               12.58MiB
Sum: 1625.4 MiB (~1.59 GB) — under the 3.5 GB budget.

CORE MODE (COMPOSE_PROFILES=""):
$ docker compose down && COMPOSE_PROFILES="" docker compose up -d
8 containers (no ollama/open-webui), all healthy in 22s
$ date -u; sleep 600; date -u   # 10 min, untouched
2026-07-23T03:16:16Z -> 2026-07-23T03:26:16Z
$ docker stats --no-stream
CONTAINER                 MEM USAGE
selfdom-paperless          547.2MiB
selfdom-paperless-db        31.41MiB
selfdom-navidrome           12.01MiB
selfdom-filebrowser         12.12MiB
selfdom-homepage            84.64MiB
selfdom-jellyfin            132.6MiB
selfdom-paperless-redis      4.043MiB
selfdom-searxng             117.2MiB
Sum: 941.2 MiB (~0.92 GB) — under the 2 GB budget.
```
Core-mode reading corroborated by two independent snapshots taken at
different points in this session (~936 MiB via a mid-session `docker
stats`, and 937 MiB reported by `scripts/smoke-test.sh`'s own RAM line
— see item 3) — consistent, not a one-off.

---

**[x] 3. All 7 web UIs reachable on documented ports; smoke test script
exits 0.**

```
$ for p in 8080 8081 8096 4533 8000 8888 3000; do curl -s -o /dev/null -w '%{http_code}\n' http://localhost:$p; done
8080 -> 200 (homepage)   8081 -> 200 (filebrowser)  8096 -> 302 (jellyfin)
4533 -> 302 (navidrome)  8000 -> 302 (paperless)    8888 -> 200 (searxng)
3000 -> 200 (open-webui)
$ COMPOSE_PROFILES="" ./scripts/smoke-test.sh    # core mode, real run
Active profiles: '' — expecting services: filebrowser homepage jellyfin
  navidrome paperless paperless-db paperless-redis searxng
All services healthy.
SERVICE          RESULT DETAIL
filebrowser      PASS   http://localhost:8081/health
jellyfin         PASS   http://localhost:8096/health
navidrome        PASS   http://localhost:4533/ping
paperless        PASS   http://localhost:8000
searxng          PASS   http://localhost:8888/search?q=test&format=json
homepage         PASS   http://localhost:8080
paperless-db     PASS   internal healthcheck
paperless-redis  PASS   internal healthcheck
ollama           SKIP   profile 'ai' inactive
open-webui       SKIP   profile 'ai' inactive
portainer        SKIP   profile 'management' inactive
INFO: total container RAM (docker stats --no-stream): 937 MiB
SMOKE TEST PASSED — all active-profile checks green.
CORE_SMOKE_EXIT:0
```

---

**[x] 4. `ollama pull` of a small model works; Open WebUI completes a
chat round-trip fully offline.**

```
$ time docker compose exec -T ollama ollama pull qwen2.5:0.5b
success (397 MB, ~12s)
$ docker compose exec -T ollama ollama list
qwen2.5:0.5b   a8b0c5157701   397 MB
$ curl -X POST localhost:3000/api/v1/auths/signup ... (first user -> admin)
token present: True
$ curl localhost:3000/api/chat/completions -H "Authorization: Bearer $TOKEN" \
    -d '{"model":"qwen2.5:0.5b","messages":[{"role":"user","content":"Reply with the single word: OK"}]}'
{"role":"assistant","content":"OK"}
```
Fully offline round-trip (Ollama has no host ports published — see
E3-T6 — the whole exchange happens over the `selfdom`/`selfdom-internal`
Docker networks).

---

**[x] 5. Paperless ingests a sample PDF; SearXNG returns results;
Jellyfin/Navidrome scan sample libraries; FileBrowser login works.**

```
FileBrowser login:
$ TOKEN=$(curl -sS -X POST localhost:8081/api/login -d '{"username":"admin","password":"<fresh randomly-generated pw from container logs>"}')
token length: 603 (non-empty JWT) -> PASS

SearXNG:
$ curl -fs "localhost:8888/search?q=selfdom&format=json" | ... len(results)
results: 36

Paperless (dropped a real PDF into consume/, restarted to trigger the
existing-file scan — same virtiofs/inotify limitation as E3-T4/
TROUBLESHOOTING.md #6, not a new finding):
$ cp sample.pdf data/paperless/consume/dod-sample.pdf
$ docker compose restart paperless
$ curl -u admin:*** localhost:8000/api/documents/
{"count": 1, "results": [{"id": 1, "title": "dod-sample"}]}

Navidrome (auto-scanned on startup, no manual trigger):
$ curl -X POST localhost:4533/auth/createAdmin ... -> HTTP 200
$ curl localhost:4533/api/song -H "x-nd-authorization: Bearer $TOKEN"
[{"title": "Sample Song", "artist": "Sample Artist", ...}]

Jellyfin (startup wizard via API, then added a Movies library):
$ curl -X POST localhost:8096/Startup/Configuration ... -> 204
$ curl -X POST localhost:8096/Startup/User ... -> 204*
$ curl -X POST localhost:8096/Startup/RemoteAccess ... -> 204
$ curl -X POST localhost:8096/Startup/Complete ... -> 204
$ curl -X POST "localhost:8096/Library/VirtualFolders?name=Movies&collectionType=movies&paths=/media/movies" -H "X-Emby-Token: $AT" -> 204
$ curl "localhost:8096/Items?Recursive=true&IncludeItemTypes=Movie" -H "X-Emby-Token: $AT"
TotalRecordCount: 1
 - sample-movie
```
*Real finding, testing-only, not a product bug:* the first attempt(s) at
`POST /Startup/User` returned `404 Not Found` when called immediately
after the container reported Docker-healthy — Jellyfin's HTTP health
endpoint responds before its internal ASP.NET Core startup/migration
pipeline has finished registering the `Startup` controller routes (~15-45s
extra after "healthy"). Confirmed by polling `GET /Startup/User` until it
returned `200` before issuing the `POST`, which then succeeded
immediately. Not a Selfdom bug and not user-facing: `docs/INSTALL.md`
correctly tells real users to complete Jellyfin's wizard in-browser (a
human clicking through screens is always slower than this window), and
`scripts/smoke-test.sh` never touches the `Startup/*` API at all — this
only bit fast scripted API calls made for this DoD pass. Also had to
reset Jellyfin's config once: a first mis-ordered attempt (called
`Startup/Complete` before `Startup/User` had succeeded) left the wizard
marked complete with no admin user created, requiring a config wipe +
redo — self-inflicted test-harness ordering mistake, not a product issue.

---

**[x] 6. Backup script produces an archive; restore on a clean host
completes in < 30 min (RTO) with data intact; daily cron example
documented (RPO ≤ 24 h).**

```
$ ./scripts/backup.sh --output-dir "$PWD/backups"
BACKUP_START: 2026-07-23T03:13:06Z
Backup complete: .../selfdom-backup-2026-07-23.tar.gz (817M)
30 3 * * * cd /Users/dyzio/Projects/selfdom && ./scripts/backup.sh --output-dir ... >> backup.log 2>&1
elapsed: 43s (stop stack -> tar -> restart stack -> all healthy again)

$ ./scripts/restore.sh backups/selfdom-backup-2026-07-23.tar.gz   # non-empty DATA_ROOT
ERROR: ... is not empty — refusing to overwrite.   (exit 1, as designed)

# Clean-host simulation: pointed DATA_ROOT at a fresh empty dir
$ ./scripts/restore.sh backups/selfdom-backup-2026-07-23.tar.gz
RESTORE_START: 2026-07-23T03:14:26Z
Restore complete.
RESTORE_ALL_HEALTHY: 2026-07-23T03:14:54Z   # 28s total, all 10 containers healthy
$ curl -u admin:*** localhost:8000/api/documents/
{"count": 1, "results": [{"id": 1, "title": "dod-sample"}]}   # data intact
```
28 seconds end-to-end (stop -> restore -> start -> all healthy), a large
margin under the 30-minute RTO target. Cleaned up afterward: removed the
throwaway restore-test dir, restored the original `.env`, brought the
original `data/` stack back up (also confirmed healthy with the document
still present).

---

**[x] 7. CI green: compose validation, shellcheck, gitleaks, smoke test.**

**Honest status: locally-equivalent verified, real Actions execution
pending a push.** No commit in this project has ever been pushed to a
remote (true across E5, E6, and this task), so "CI green" cannot be
literally observed — this box is checked on the strength of running
every job's exact equivalent commands locally, for real, one more time
as a final pre-release confirmation:

```
$ grep -nE 'image:.*:latest' compose.yaml || echo "no :latest (good)"
no :latest (good)
$ grep -nE '^[[:space:]]*image:[[:space:]]*[^:[:space:]]+[[:space:]]*$' compose.yaml || echo "no unpinned images (good)"
no unpinned images (good)
$ docker compose --env-file .env.example config -q && echo CONFIG_OK
CONFIG_OK
$ shellcheck scripts/*.sh; echo $?
0
$ gitleaks detect --source .
46 commits scanned. no leaks found.
$ docker run --rm -v "$PWD":/repo -w /repo rhysd/actionlint:1.7.7; echo $?
0   (workflow YAML still parses clean)
$ ./scripts/verify-arm64.sh
All 11 pinned images publish amd64 + arm64.  EXIT: 0
$ docker run --rm -v "$PWD":/input -w /input lycheeverse/lychee:sha-15f3ba2 \
    --no-progress --exclude-all-private --exclude 'docs\.paperless-ngx\.com' \
    --accept '100..=103,200..=299,302,429' './*.md' './docs/**/*.md'
58 Total, 47 OK, 0 Errors, 11 Excluded, 1 Redirect   (includes the new
    RELEASE_NOTES_v0.1.0.md and updated CHANGELOG.md)
$ COMPOSE_PROFILES="" ./scripts/smoke-test.sh   # simulates the CI smoke-test job's checks
SMOKE TEST PASSED — all active-profile checks green.  (full transcript: item 3)
```
Every job in `.github/workflows/ci.yml` (`static-checks`, `smoke-test`,
`arm64-manifests`) has a real, passing local equivalent above. Treat "CI
green" as **locally-equivalent verified, not Actions-verified** until
the first real push produces an observed green run.

---

**[x] 8. Docs complete (README, INSTALL, CONFIGURATION, BACKUP,
TROUBLESHOOTING, CONTRIBUTING, SECURITY, ROADMAP, CHANGELOG).**

```
$ wc -l docs/*.md README.md CONTRIBUTING.md SECURITY.md ROADMAP.md CHANGELOG.md
150 docs/BACKUP.md   163 docs/CONFIGURATION.md   156 docs/INSTALL.md
267 docs/TROUBLESHOOTING.md   137 README.md   53 CONTRIBUTING.md
42 SECURITY.md   24 ROADMAP.md   65 CHANGELOG.md (now includes [0.1.0])
```
All present, all non-empty, all link-checked clean (item 7 above).
`CHANGELOG.md`'s `[Unreleased]` content moved under `## [0.1.0] -
2026-07-23` and expanded to reflect the actual full v0.1.0 scope (all 8
services, ops scripts, CI, docs), not just the old E1-scaffolding-only
line it had before this task.

---

**[x] 9. Works on amd64 and arm64 (CI matrix or manual verification
noted in release).**

```
$ ./scripts/verify-arm64.sh
[ OK ] filebrowser/filebrowser:v2.63.18-s6 — amd64 + arm64 published
... (all 11 images) ...
All 11 pinned images publish amd64 + arm64.  EXIT: 0
```
Plus real (not just manifest-inspected) arm64 execution evidence: this
entire DoD pass — every boot, backup, restore, service test — ran live
on Colima, a genuine Linux VM on Apple Silicon (arm64), not emulation.
`RELEASE_NOTES_v0.1.0.md`'s "Architecture / platform support" section
states this plainly for the release notes.

---

**[x] 10. Tag `v0.1.0` with changelog.**

`CHANGELOG.md` updated with a full `## [0.1.0] - 2026-07-23` section
(see item 8). **`git tag` deliberately NOT run** — tagging, pushing, and
creating the GitHub Release are explicit human-confirmed steps outside
this task's scope. `RELEASE_NOTES_v0.1.0.md` (new file, repo root) is a
staging draft for a human to paste into the GitHub Release UI when they
do tag — it covers what's in the box, known limitations (LAN-only, no
TLS), a `ROADMAP.md` link, and both open items below.

---

### Deviations / open items carried into the release

1. **Ollama dual-network placement — still awaiting explicit human
   sign-off**, unchanged since E3-T6 (see that section above for full
   reasoning). Not touched during this task.
2. **CI has never actually run** — see item 7 above. Locally-equivalent
   verified only.
3. Testing-only Jellyfin `Startup/User` 404 race (item 5 above) — not a
   product bug, but worth a one-line callout if the project ever adds a
   scripted/API-driven Jellyfin bootstrap path (e.g. an installer).

Post-DoD-pass cleanup: `docker compose down` (never `-v`); local test
artifacts (`backups/`, restore-test scratch dirs, `.env`) are all
gitignored scratch, not committed.

Commit: `docs: log E7-T1 Global DoD checklist` (+ `docs: update
CHANGELOG.md and add RELEASE_NOTES_v0.1.0.md for v0.1.0`)
