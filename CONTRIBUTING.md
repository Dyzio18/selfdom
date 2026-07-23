# Contributing to Selfdom

Thanks for considering a contribution. Selfdom's prime directive is
**simplicity is a feature** — keep that in mind for every change. By
participating in this project you agree to abide by the
[Code of Conduct](CODE_OF_CONDUCT.md).

## Ground rules

- **Official images only.** No custom Dockerfiles, no forking upstream apps.
  Selfdom orchestrates; it does not modify.
- **One task = one PR.** Keep changes small and focused. Don't bundle
  unrelated fixes into a feature PR.
- **No `:latest` tags.** Every image must be pinned to an explicit version
  that you've verified exists upstream.
- **No secrets in git.** Never commit `.env` or real credentials — only
  `.env.example` with placeholders.
- **Scripts must be shellcheck-clean**, start with `#!/usr/bin/env bash`
  and `set -euo pipefail`, and be safe to re-run (idempotent).
- **Every service needs a healthcheck.** Dependent services must use
  `depends_on: condition: service_healthy`.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/):

```
feat(paperless): add OCR language env var
fix(backup): handle missing DATA_ROOT gracefully
docs: clarify Navidrome scan schedule
ci: add shellcheck job
```

## Submitting a change

1. Fork the repo and create a branch from `main`.
2. Make your change, keeping it scoped to a single task/fix.
3. Run the relevant verification locally:
   - `docker compose config -q`
   - `shellcheck scripts/*.sh` (if you touched a script)
   - `./scripts/smoke-test.sh` (if the stack is running)
4. Open a PR describing what changed and why. Link any related issue.
5. CI must be green before merge (compose validation, shellcheck,
   gitleaks, smoke test).

## Reporting bugs / requesting features

Open a GitHub issue. For security vulnerabilities, see
[SECURITY.md](SECURITY.md) instead — do not open a public issue.

## Out of scope for now

See [ROADMAP.md](ROADMAP.md) for what's intentionally deferred (reverse
proxy/TLS, additional service profiles, etc). PRs adding out-of-scope
features will be redirected there rather than merged.
