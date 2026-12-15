# Plugins & Developer API

Pillar exposes an optional local HTTP API so scripts and tools can show **activities** and **notices** on the island.

## Enabling
1. Settings → Modules → turn on **Developer API** (off by default).
2. Menu bar → **Copy Developer API Token**. The token is random, per-install and stored in the Keychain.
3. The server listens only on `127.0.0.1:9999`.

## Security model
- `Authorization: Bearer <token>` required on every request (constant-time comparison).
- `Host` must be `127.0.0.1`, `localhost` or `[::1]`; requests with an `Origin` header (browsers) are refused.
- 64 KB body limit, strict validation, global rate limit (burst 40, 20 req/s), max 8 activities per plugin.
- Plugins declare permissions (`activities`, `notifications`) when registering and can use nothing else.
  Their activities are namespaced as `plugin.<plugin-id>.<id>`; plugins cannot raise `critical` priority.
- No shell execution and no access to other app data.

## Endpoints
| Method | Path | Body |
|---|---|---|
| GET | `/v1/health` | – |
| POST | `/v1/plugins/register` | `{"id","name","version","permissions":["activities","notifications"]}` |
| POST | `/v1/activities` | `{"plugin","id","title","subtitle?","icon?","progress?","priority?","state?","expiresInSeconds?"}` |
| DELETE | `/v1/activities/{plugin}/{id}` | – |
| POST | `/v1/notifications` | `{"plugin","title","subtitle?","icon?","level?"}` |

`icon` is an SF Symbol name, `progress`/`level` are 0…1, `priority` is `low|normal|high`.

## Example
```bash
TOKEN=...   # from the menu bar item
curl -H "Authorization: Bearer $TOKEN" -d '{"id":"demo","name":"Demo","version":"1.0","permissions":["activities"]}' \
  http://127.0.0.1:9999/v1/plugins/register
curl -H "Authorization: Bearer $TOKEN" -d '{"plugin":"demo","id":"build","title":"Building","progress":0.4,"icon":"hammer.fill","expiresInSeconds":60}' \
  http://127.0.0.1:9999/v1/activities
```

## Not yet implemented
In-process plugin bundles, plugin-registered commands/UI, MCP compatibility (planned; see FEATURE_STATUS.md).
