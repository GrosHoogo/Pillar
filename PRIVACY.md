# Privacy

Pillar is local-first. There is no account, no analytics and no telemetry.

| Feature | What it reads | Network |
|---|---|---|
| Battery | system power / audio state | none |
| Now Playing | playback notifications from Music/Spotify; with your Automation permission, artwork and playhead | Spotify artwork: the track ID is sent to open.spotify.com (public oEmbed) and the image is fetched from Spotify's CDN. Lyrics (opt-in, off by default): artist, title, album and duration go to lrclib.net |
| Clipboard (opt-in) | text/images/file paths you copy, stored under `~/Library/Application Support/Pillar`; password managers and concealed items are skipped | none |
| Downloads (opt-in) | file names in `~/Downloads` | none |
| AI Usage | token counts from `~/.claude/projects` (prompts are never read) | none |
| Windows port (`windows/`) | Same principles as the Mac app: system media session (title, artist, artwork) for Now Playing; clipboard text and file lists only if you turn history on (kept in `%APPDATA%\Pillar`, never images); CPU and memory counters | Lyrics (opt-in, off by default): artist, title, album and duration go to lrclib.net. Weather (opt-in): coordinates rounded to about 1 km go to open-meteo.com. Claude limits (opt-in): Claude Code's login file `%USERPROFILE%\.claude\.credentials.json` is read and its token sent to `api.anthropic.com` (never stored or logged). Calendar (opt-in): read through Windows' appointments store, never copied. Nothing else leaves the PC. No telemetry. |
| Live Claude limits (opt-in, off by default) | Claude Code's login from your Keychain, used only as a bearer token | one request to `api.anthropic.com/api/oauth/usage` per refresh (at most every 2 min while the island is open). The token (Claude Code's, or one you paste in Settings, kept in Pillar's own Keychain item) is held in memory for the request: never written to files, logged or refreshed by Pillar. Only the token is sent; no prompts, no file names. macOS asks for Keychain access first. The endpoint is not a documented public API and may change. |
| Developer API (opt-in) | nothing; accepts local requests on 127.0.0.1 | local only |
| Command palette | installed app names, optional `commands.json` | opens a web search only when you pick one |

Permissions are requested only when you use the feature that needs them. API tokens live in the Keychain.

**Weather (opt-in, off by default):** uses CoreLocation once when the island opens (at most every 20 minutes) and sends your coordinates, rounded to about 1 km, to open-meteo.com. The city name comes from Apple's geocoder.
