# Security Policy

Pillar is local-first: no account, no telemetry, no network requests in the current build.

## Reporting a vulnerability
Please open a private security advisory on the GitHub repository rather than a public issue.

## Principles
- Public Apple APIs only; no private selectors.
- Secrets (API keys) will be stored in the Keychain, never in files or logs.
- The planned local developer API will be off by default, bound to 127.0.0.1, and token-protected.
- Permissions are requested only when a feature needs them.
