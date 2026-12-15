# Development

```bash
Scripts/check.sh          # build + unit tests (scratch path outside iCloud-synced folders)
Scripts/make-app.sh debug # builds build/Pillar.app (ad-hoc signed)
swift run Pillar          # run unbundled (Automation prompts attribute poorly; prefer the .app)
```
Building inside `~/Desktop` can fail at codesign because iCloud adds Finder metadata; the scripts use
`~/.cache/pillar-build` to avoid that. Requires Xcode 16+ and macOS 14+. Pillar is macOS-only.
See ARCHITECTURE.md for structure.
