# Contributing

1. Fork and branch from `main`.
2. `Scripts/check.sh` must pass (build + tests). Add tests for logic in `PillarCore`.
3. Use conventional commits (`feat(scope): …`, `fix: …`, `docs: …`), one logical change per commit.
4. Public Apple APIs only; no private selectors. Never fake functionality — document limits in FEATURE_STATUS.md.
5. Keep modules independent: a module talks to the island only through `ModuleContext`.

## Keep personal data out of the repository
Pillar reads sensitive local data at runtime (Claude Code logs and login, clipboard, calendar, playback, location). None of it may be committed:
- Never paste real tokens, log lines, track names, event titles, screenshots of your own desktop or paths containing your user name into code, tests, docs or issues. Use obviously fake fixtures.
- Debug flags such as `--snapshot-*`, `--fake-track` and `--fake-limits` exist only in debug builds and use fake values.
- Pillar logs never include track titles, file names, clipboard content or credentials; keep it that way (`privacy: .private` is the default; use `.public` only for non-personal values).
