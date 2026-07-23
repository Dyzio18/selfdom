## What changed and why

<!-- One task = one PR (see CONTRIBUTING.md). Keep it scoped. -->

## Checklist

- [ ] `docker compose config -q` passes
- [ ] `shellcheck scripts/*.sh` passes (if you touched a script)
- [ ] `./scripts/smoke-test.sh` passes against a running stack (if relevant)
- [ ] No `:latest` or floating image tags
- [ ] No secrets committed (`.env`, real credentials)
- [ ] Docs updated if behavior/config changed

## Related issue

Closes #
