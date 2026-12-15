# Contributing

1. Fork and branch from `main`.
2. `Scripts/check.sh` must pass (build + tests). Add tests for logic in `PillarCore`.
3. Use conventional commits (`feat(scope): …`, `fix: …`, `docs: …`), one logical change per commit.
4. Public Apple APIs only; no private selectors. Never fake functionality — document limits in FEATURE_STATUS.md.
5. Keep modules independent: a module talks to the island only through `ModuleContext`.
