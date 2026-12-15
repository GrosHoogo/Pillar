# Privacy

Pillar is local-first. There is no account, no analytics and no telemetry.

| Feature | What it reads | Network |
|---|---|---|
| Battery, Volume | system power / audio state | none |
| Now Playing | playback notifications from Music/Spotify; with your Automation permission, artwork and playhead | Spotify artwork is fetched over HTTPS from the URL Spotify provides |
| Clipboard (opt-in) | text/images/file paths you copy, stored under `~/Library/Application Support/Pillar`; password managers and concealed items are skipped | none |
| Downloads (opt-in) | file names in `~/Downloads` | none |
| AI Usage | token counts from `~/.claude/projects` (prompts are never read) | none |
| Developer API (opt-in) | nothing; accepts local requests on 127.0.0.1 | local only |
| Command palette | installed app names, optional `commands.json` | opens a web search only when you pick one |

Permissions are requested only when you use the feature that needs them. API tokens live in the Keychain.
