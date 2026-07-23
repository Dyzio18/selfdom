# TODO — open items before/around v0.1.0

Everything else in the plan (E1–E7) is implemented, live-verified, and
committed on `implement/v0.1.0` — see `PROGRESS.md` for full evidence.
What's left is a short list of items that genuinely need a human decision
or a real push/publish action, not more implementation work. Each entry
says why it's blocked rather than just "TODO".

## Needs your explicit sign-off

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
still awaiting your explicit yes/no.

**What I need from you:** confirm this is acceptable, or tell me how
you'd rather resolve the G4-vs-task conflict (e.g. accept that `ollama
pull` requires a one-time manual `docker compose exec` workaround
instead, or some other approach).

## Needs a real push (can't be done by me without your go-ahead)

### 2. Tag `v0.1.0` and create the GitHub Release

Deliberately left undone. `CHANGELOG.md` has the `[0.1.0]` section,
`RELEASE_NOTES_v0.1.0.md` (repo root, not part of the shipped tree) is a
ready-to-paste draft for the GitHub Release UI. Creating the tag and
pushing it is a visible, hard-to-reverse action — I stopped short of it
on purpose. Once you're happy with items 1 and 3, say the word and I'll
run `git tag v0.1.0` (and push it / open the Release, if you also want
me to go that far).

After the release is created, `RELEASE_NOTES_v0.1.0.md` becomes
redundant (its content lives on in the GitHub Release + CHANGELOG.md) —
delete it at that point rather than shipping it as a permanent repo
file; it's not part of the plan §3 directory layout.

### 3. CI has never actually run

Nothing has ever been pushed to a remote for this project. Every check
in `.github/workflows/ci.yml` (compose validation, `:latest`-tag guard,
shellcheck, gitleaks, markdown links, full-stack smoke test, arm64
manifest check) has been run *locally* with the exact same commands/tools
the workflow uses, and all pass — but a real Actions run would also
exercise things that can't be verified locally: the pinned marketplace
action versions actually resolving, `gitleaks-action`'s license-check
behavior, `ubuntu-latest` runner RAM headroom for the smoke-test job,
and the failure-path artifact upload. Confirmed low-risk based on local
evidence, but genuinely unverified until a real PR runs it.

## Not blocking, informational only

### 4. Jellyfin `Startup/*` API returns 404 if called too soon after "healthy"

Found during E7's automated boot testing: Jellyfin's Docker healthcheck
reports healthy ~15–45s before its ASP.NET routing layer finishes
registering the `/Startup/*` endpoints, so a script that calls the
startup-wizard API immediately after `docker compose up` can get a
transient 404. Not a real bug and not user-facing — `docs/INSTALL.md`
correctly points users at the in-browser setup wizard (which just waits
for the page to load, no race), and `scripts/smoke-test.sh` never
touches this API. Only matters if someone later scripts a fully headless
Jellyfin bootstrap. No action needed unless that changes.
