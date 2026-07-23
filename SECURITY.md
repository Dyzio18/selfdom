# Security Policy

## Supported Versions

Selfdom is pre-1.0. Security fixes are made against the latest tagged
release only.

| Version | Supported |
| ------- | --------- |
| latest tag | ✅ |
| older tags | ❌ |

## Reporting a Vulnerability

**Do not open a public GitHub issue for security vulnerabilities.**

Report privately via GitHub's
[private vulnerability reporting](https://github.com/Dyzio18/selfdom/security/advisories/new)
for this repository. Include:

- A description of the vulnerability and its impact.
- Steps to reproduce (config, commands, affected service/version).
- Any suggested fix, if you have one.

You should receive an acknowledgement within 5 business days. We'll work
with you to understand and address the issue, and credit you in the
release notes unless you prefer to stay anonymous.

## Scope

In scope: the Selfdom `compose.yaml`, scripts, and shipped configuration
(`config/`). Selfdom orchestrates official upstream images and does not
modify them — vulnerabilities in an upstream application itself (e.g.
Jellyfin, Paperless-ngx) should be reported to that project directly.

## Known architectural boundaries (v0.1.0)

- LAN-only by design; no built-in HTTPS/reverse proxy in this release.
  Do not expose the stack directly to the public internet.
- The optional `management` profile (Portainer) mounts `docker.sock`,
  granting root-equivalent host access. It is off by default — enable
  it only on trusted hosts. See `docs/CONFIGURATION.md`.
