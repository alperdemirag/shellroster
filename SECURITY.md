# Privacy and security

ShellRoster is a local wrapper for Codex CLI. The picker displays account addresses, quota and reset times. Codex handles sign-in and can contact its service. The shared history feature can expose previous work to another account. Read the [platform notes](docs/behavior.md) before opting in.

## Before sharing a report

- Reproduce the issue in a disposable profile with invented accounts such as `studio@example.com`. Prefer a short text description over a screenshot.
- Include the operating system, shell version, Codex version, menu action, sharing state, expected result and observed result.
- Remove real account names, project paths, organization or thread IDs, repository URLs and terminal history. Check screenshots for other tabs, prompts and notifications.
- Keep sign-in files, settings, access tokens, API keys, MCP configuration, local databases, session records and backups private. Review diagnostic output by hand before sharing any excerpt.

## Reporting a vulnerability

If **Security → Report a vulnerability** is available on the repository, use that private form with a minimal fictional example. If it is unavailable, ask for a private reporting channel in a public issue. Leave out vulnerability details, reproduction steps and sensitive data until a private channel is available.

If a secret was exposed, revoke or rotate it through its provider and review affected sessions. Removing a public post alone cannot invalidate a copied secret.
