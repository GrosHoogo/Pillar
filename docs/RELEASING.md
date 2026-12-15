# Releasing Pillar

Two installers come out of one workflow, `.github/workflows/release.yml`:

| Platform | File | Built by |
|---|---|---|
| macOS 14+ | `Pillar-<version>.dmg` (drag Pillar onto Applications) | `Scripts/make-dmg.sh` |
| Windows 10 / 11 (x64) | `Pillar-Setup-<version>.exe` (per-user installer, no admin rights) | `windows/installer/Pillar.iss` (Inno Setup) |
| Windows 10 / 11 (x64) | `Pillar-<version>-portable-win-x64.exe` (single file, nothing to install) | `dotnet publish` |

The Windows exe is **self-contained** (about 75 MB): it carries .NET 8, so there is nothing else to install.

## Cut a release
1. Make sure `main` is green (CI and Windows workflows).
2. Update `CHANGELOG.md`.
3. Tag and push:
   ```bash
   git tag v0.2.0
   git push origin v0.2.0
   ```
4. The **Release** workflow tests, builds both platforms and creates a **draft** release with the files and a
   `SHA256SUMS.txt`. Read it, then press **Publish release** on GitHub. Versions below 1.0 are marked as pre-releases.

Without a tag (a manual run from the Actions tab, or a change to a packaging file) the same builds run and the files are
kept as workflow artifacts for a few days. No release is created.

## Build locally
```bash
Scripts/make-dmg.sh 0.2.0          # macOS: writes build/Pillar-0.2.0.dmg
```
```powershell
# Windows (needs the .NET 8 SDK; the installer needs Inno Setup 6)
dotnet publish windows\src\Pillar.App -c Release -r win-x64 --self-contained true `
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true `
  -p:DebugType=none -p:Version=0.2.0 -o windows\publish
iscc /DAppVersion=0.2.0 windows\installer\Pillar.iss      # writes windows\dist\Pillar-Setup-0.2.0.exe
```

## What users see (the builds are not signed with a paid certificate)
- **macOS:** the app is ad-hoc signed and **not notarized**, so Gatekeeper asks for confirmation once: right-click the app,
  choose **Open**, then **Open** again (or System Settings > Privacy & Security > **Open Anyway**). The DMG contains a short
  note saying so.
- **Windows:** the exe has no Authenticode signature, so SmartScreen may show "Windows protected your PC". Click **More
  info**, then **Run anyway**. The warning fades as a signed or well-downloaded file builds reputation.
- Both are normal for an unsigned open-source app. Everything is built by a public workflow from the tagged source, and
  `SHA256SUMS.txt` lets anyone verify their download.

## What is not done yet
| Item | Needs |
|---|---|
| macOS Developer ID signing and notarization | A paid Apple Developer account. Secrets to add in CI: the Developer ID certificate as base64 + its password, and an App Store Connect API key (or Apple ID app-specific password) for `notarytool`. |
| Windows code signing | A code-signing certificate (or Azure Trusted Signing) and its secrets; the step would sign `Pillar.exe` before it is packaged and then the installer. |
| Sparkle (macOS) and automatic updates (Windows) | A signing key pair for the update feed, and a hosted appcast. |
| Homebrew Cask | A stable, notarized DMG URL and its SHA-256. |
| ARM64 Windows | Add `win-arm64` to the publish matrix; not tested. |

None of these is faked: until the credentials exist, the builds stay unsigned and the documentation says so.

## Installer details
- Installs per user into `%LOCALAPPDATA%\Programs\Pillar`, adds a Start menu entry, and optionally a desktop shortcut and
  "start with Windows" (the same per-user `Run` entry the app's own setting uses).
- Uninstall removes the program but **keeps** your settings and history in `%APPDATA%\Pillar` (delete that folder to erase them).
- The installer asks you to close a running Pillar first (it checks the app's single-instance mutex).
- English and French installer languages.
