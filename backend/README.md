# FitLog backend proxy

Small backend that forwards FitLog’s **OpenAI** and **MuscleWiki form guide** requests using **your** API keys. Keys stay on the server; the app only talks to this URL.

**Requires:** Node 18+ (for `fetch`). Run `npm install` in `backend/` so `cbor-x` is available for App Attest CBOR.

**Environment variables:**

| Variable            | Required                         | Default       | Description                         |
|---------------------|----------------------------------|---------------|-------------------------------------|
| `OPENAI_API_KEY`    | Yes (for chat)                   | —             | Your OpenAI API key                 |
| `OPENAI_MODEL`      | No                               | `gpt-6-luna`  | Model ID. Unset or blank uses the default. A set value overrides it. |
| `MUSCLEWIKI_API_KEY`| Yes (for form guide routes)      | —             | Your MuscleWiki API key (`mw_…`)    |
| `FITLOG_PROXY_SHARED_SECRET` | **Required in production** | — | Shared secret the iOS app sends as `X-FitLog-Proxy-Secret` |
| `REQUIRE_PROXY_SECRET` | No                            | —             | Set `1` to require secret even outside `NODE_ENV=production` |
| `CHAT_RATE_LIMIT_PER_MIN` | No | `10` | Per-IP chat burst limit |
| `RATE_LIMIT_CHAT_PER_DAY` / `CHAT_RATE_LIMIT_PER_DAY` | No | `300` | Per-IP daily chat backstop for **legacy** (unattested) requests |
| `FORM_GUIDE_RATE_LIMIT_PER_MIN` / `_PER_DAY` | No | `30` / `300` | Per-IP form-guide JSON limits |
| `FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN` | No | `300` | Per-IP video Range-request limit (separate from JSON) |
| `MAX_CHAT_TOKENS` / `MAX_CHAT_MESSAGES` / `MAX_CHAT_CHARS` | No | `2048` / `28` / `40000` | Chat body caps. Roles must be `system`, `user`, or `assistant`. |
| `ALLOW_FORM_GUIDE_STREAM` | No | enabled | Set `0` to disable branded video proxy |
| `ATTEST_MODE` | No | `off` | `off` \| `report` \| `enforce` App Attest rollout |
| `LEGACY_CHAT_UNTIL` | No | — | ISO-8601 grace deadline; unattested chat still allowed in `enforce` until this instant |
| `APPLE_TEAM_ID` | For attest | — | 10-character Apple team id used in `SHA256("<APPLE_TEAM_ID>.com.acianfrocco.FitLog")` |
| `ATTEST_SESSION_SECRET` | For attest | — | HS256 secret for 15-minute session JWTs |
| `INSTALL_HASH_SALT` | For attest / quotas | — | HMAC salt for install and subscriber ids (never log raw key ids or RC user ids) |
| `QUOTA_COACH_PER_DAY` | No | `40` | Attested coachChat calls per install (and per subscriber) per UTC day |
| `QUOTA_PROGRAM_PER_DAY` | No | `12` | Attested programGeneration calls per install / subscriber per UTC day |
| `QUOTA_OTHER_PER_DAY` | No | `40` | Attested `other` calls per install / subscriber per UTC day |
| `QUOTA_INSTALL_CHAT_PER_DAY` | No | `80` | Attested total chat calls per install / subscriber per UTC day |
| `ATTEST_RATE_LIMIT_PER_MIN` | No | `30` | Per-client limit on `/v1/attest/*` |
| `ATTEST_GLOBAL_RATE_LIMIT_PER_MIN` | No | `300` | Process-wide App Attest request cap. Incremented only after the per-client limit passes. |
| `TRUST_PROXY` | No | auto | `1` forces trusted-proxy mode; `0` forces direct mode. Default: trust private/loopback peers (Render/Fly/Railway). |
| `ATTEST_MAX_CHALLENGES` | No | `10000` | Cap on outstanding in-memory App Attest challenges |
| `ATTEST_MAX_CHALLENGES_PER_CLIENT` | No | `8` | Outstanding challenges per client |
| `ATTEST_ALLOW_DEV` | No | — | Set `1` to accept the `appattestdevelop` AAGUID |
| `ALLOW_DEV_ATTEST_BYPASS` | No | — | Set `1` to accept `X-FitLog-Debug-Attest` **only** when `NODE_ENV !== "production"` |
| `DEV_ATTEST_BYPASS_TOKEN` | When bypass on | — | Compared timing-safe to `X-FitLog-Debug-Attest` |

Chat completions cap the completion budget at **2048** tokens per request by default (`MAX_CHAT_TOKENS`). The client still sends `max_tokens`; for `gpt-6-luna` the proxy maps that to `max_completion_tokens` and sets `reasoning_effort` to `none`. Luna’s default effort is `medium`, which spends the budget on reasoning tokens and rejects `temperature`. `none` keeps the previous non-reasoning budget and allows the temperature the app already sends (split builder uses `0.28`).

The proxy forwards `stream: true` as server-sent events (so Coach chat is not forced into a second non-streaming call), forwards `response_format: { "type": "json_object" }` when the client asks for JSON, and forwards a finite `temperature` clamped to `0..2`. Other `response_format` values, non-numeric temperatures, and sampling fields the app does not use (`top_p`, penalties) are dropped. Any other `OPENAI_MODEL` keeps the legacy `max_tokens` field and does not send `reasoning_effort`.

In production (`NODE_ENV=production` or `REQUIRE_PROXY_SECRET=1`), requests fail with **503** if `FITLOG_PROXY_SHARED_SECRET` is unset.

### Cost controls (launch checklist)

1. Set `FITLOG_PROXY_SHARED_SECRET` on the host and in the iOS Release archive.
2. Set OpenAI project **hard monthly budget** + email alerts (50% / 80% / 100%).
3. Confirm MuscleWiki plan quotas / alerts.
4. Prefer a paid always-on host so cold starts and emptied in-memory rate buckets do not look like outages.
5. Verify: no secret → **401** (or **503** if secret required but missing); burst chat → **429**.

## Run locally

```bash
cd backend
export OPENAI_API_KEY=sk-your-key-here
export MUSCLEWIKI_API_KEY=mw-your-key-here
npm start
```

Server listens on port 3000. The app will call `http://localhost:3000` only when using the Simulator against your machine (see iOS setup below); for a real device or TestFlight use a deployed URL.

## Deploy (pick one)

### Railway

1. [railway.app](https://railway.app) → New Project → Deploy from GitHub (or “Empty project” and connect repo).
2. Add a service: **Deploy from GitHub** → select your repo, set **Root Directory** to `backend` (or push only the backend folder).
3. In the service: **Variables** → add `OPENAI_API_KEY`, `MUSCLEWIKI_API_KEY`, and `FITLOG_PROXY_SHARED_SECRET`.
4. Deploy. Note the public URL (e.g. `https://your-app.up.railway.app`). No extra config needed; Railway runs `npm start` by default if you have a `package.json` in the deploy root.
5. Set the same `FITLOG_PROXY_SHARED_SECRET` value in the iOS app (`Info.plist` key `FITLOG_PROXY_SHARED_SECRET` or Xcode scheme env).

### Render

1. [render.com](https://render.com) → New → Web Service.
2. Connect repo, set **Root Directory** to `backend`.
3. **Build command:** (leave empty or `npm install`)  
   **Start command:** `npm start`
4. **Environment** → add `OPENAI_API_KEY`, `MUSCLEWIKI_API_KEY`, and `FITLOG_PROXY_SHARED_SECRET`.
5. Deploy. Use the service URL as the base URL in the app (e.g. `https://the-workout-log.onrender.com`).
6. Mirror `FITLOG_PROXY_SHARED_SECRET` in the iOS app configuration.

`OPENAI_MODEL` is optional and is **not** pinned in this repo (there is no `render.yaml`). When it is unset or blank, a deploy uses `gpt-6-luna`. If the Render dashboard still has `OPENAI_MODEL=gpt-4o-mini`, set it to `gpt-6-luna` or delete the variable after this version ships — a saved value overrides the code default, and `gpt-4o-mini` shuts down on January 14, 2027.

`MAX_CHAT_MESSAGES` is also optional. The code default is **28**. If the dashboard pins it to `24` or `25`, raise it to `28` or remove it.

Quota storage defaults to an in-process `Map` (`quota_store: "memory"`). Do **not** provision Redis, Upstash, or Render Key Value for this sprint. The store API is async so a KV adapter can be added later.

### Fly.io

```bash
cd backend
fly launch
# set OPENAI_API_KEY when prompted or: fly secrets set OPENAI_API_KEY=sk-...
fly secrets set MUSCLEWIKI_API_KEY=mw-...
fly deploy
```

Use `https://your-app-name.fly.dev` as the base URL.

---

## API

### Health

- **GET** `/health` — returns `{"ok":true,"service":"fitlog-proxy","formGuide":true}`. Does **not** call OpenAI or MuscleWiki. The iOS app pings this on launch when using proxy base URLs so hosts that sleep after idle (e.g. Render free tier) start warming up before the user needs AI or form guide features.

### Paywall funnel counts

- **POST** `/v1/funnel-counts`
- Requires `X-FitLog-Proxy-Secret`. Does **not** use App Attest, `X-FitLog-RC-User`, or any device identifier.
- Body (unknown keys or values → **400**): `{ "day": "YYYY-MM-DD", "app_version": "1.6", "counts": { "paywall_shown": 2 } }`
- Body limit **4096** bytes. Global in-memory rate limit default **30**/min (`FUNNEL_COUNTS_RATE_LIMIT_PER_MIN`).
- This route does not log the request IP, headers, or anything per upload. Accepted batches update **combined** totals only in a small JSON store under `FUNNEL_STATE_DIR` (default `./.funnel-state` for local dev). The directory is created at startup (`mkdir -p`). Writes are serialized in-process and flushed atomically (temp file + fsync + rename).
- Each `day|app_version` key stores summed `counts`, an upload counter, and whether that closed day was already emitted to logs. The **open** UTC day is never logged.
- After a UTC day closes, the server waits **`FUNNEL_EMIT_GRACE_DAYS`** (default **14**, matching the iOS client’s 14-day UserDefaults retention for unsent completed days) before emitting. Until then, uploads for that day keep merging into the restart-safe store. Late uploads after emission are accepted with **200** but do not change stored totals or logs (no per-upload lines).
- When the grace window ends, stdout gets **exactly one** line per closed `day|app_version`: `funnel_counts_daily {"day","app_version","counts"}` when uploads ≥ `FUNNEL_MIN_UPLOADS` (default **3**), or `funnel_counts_daily {"day","app_version","suppressed":true}` with no counts when the cohort is too small. Emission runs at startup and every 15 minutes. Emitted keys are pruned only after **grace + 7** UTC days.
- **Production (Render):** mount a persistent disk (for example at `/var/data`) and set `FUNNEL_STATE_DIR=/var/data/funnel-state` so totals survive restarts. Without persistent storage, open-day totals are lost on deploy/restart; nothing per-upload is ever written to logs either way.
- **Read totals:** filter Render stdout for `funnel_counts_daily`. One line per closed `day` + `app_version`; ignore `suppressed:true` rows when you need numeric counts.

### OpenAI (Chat Completions)

Single forwarding endpoint, same shape as OpenAI Chat Completions:

- **POST** `/v1/chat/completions`
- **Body:** `{ "messages": [{"role":"system","content":"..."},{"role":"user","content":"..."}], "max_tokens": 500 }`
- Optional fields the proxy forwards after sanitizing: `temperature` (number, clamped to 0..2), `response_format` (`{ "type": "json_object" }` only), `stream` (boolean `true` only). Streaming requests also send `stream_options: { include_usage: true }` upstream so the proxy can log token usage.
- Optional request headers: `X-FitLog-AI-Kind` (`coachChat` \| `programGeneration` \| `other`, default `other`), `X-FitLog-Client-Version`, `X-FitLog-RC-User`, `Authorization: Bearer <session JWT>`.
- Each chat call emits one stdout JSON line `{"evt":"ai_usage",...}` with token counts, latency, hashed install id, and `auth`. Rejections emit `{"evt":"ai_reject",...}`. Prompt text, response text, raw IPs, and raw RevenueCat ids are never logged.
- **Response:** Same as [OpenAI Chat Completions](https://platform.openai.com/docs/api-reference/chat/create). The server forces `model` from `OPENAI_MODEL` (default `gpt-6-luna`) and adds the API key. `stream: true` is passed through as `text/event-stream` rather than buffered into a JSON body.

### App Attest (optional rollout)

All attest routes require `X-FitLog-Proxy-Secret`.

| Route | Body | Result |
|-------|------|--------|
| `POST /v1/attest/challenge` | `{ "purpose": "attest" \| "assert" }` | `{ "challenge", "expiresIn": 300 }` |
| `POST /v1/attest/verify` | `{ keyId, attestation, challenge }` | Stores the attested public key |
| `POST /v1/attest/session` | `{ keyId, assertion, challenge }` | HS256 JWT, 15-minute TTL |

Form-guide routes stay on the shared secret + IP limits.

Attest client identity: if the TCP peer is a trusted proxy (private or loopback address, or `TRUST_PROXY=1`), the proxy uses the **rightmost** `X-Forwarded-For` hop that the edge appended. The leftmost value is ignored because a client can spoof it. Direct connections (`TRUST_PROXY=0`, or a public peer) key on `req.socket.remoteAddress` and ignore `X-Forwarded-For`. The existing chat IP limiter is unchanged and still uses the first `X-Forwarded-For` value.

#### Rollout (`off` → `report` → `enforce`)

1. Deploy with `ATTEST_MODE=off` (default). Unattested chat keeps working. Confirm `ai_usage` logs.
2. Ship an iOS build that can attest, then set `ATTEST_MODE=report`. Unattested chat still succeeds; logs show `auth: "attested"` vs `"legacy"`.
3. Set `LEGACY_CHAT_UNTIL` to a ~30-day ISO-8601 deadline, then `ATTEST_MODE=enforce`. Unattested chat is **401** `attest_required` after that deadline.
4. **Rollback:** set `ATTEST_MODE=report` or `off`. No data migration is required. In-memory quotas reset on process restart.

Set `FITLOG_AI_BASE_URL` in the iOS app to this service URL.

### MuscleWiki (Form guide)

Proxies MuscleWiki with the server’s `MUSCLEWIKI_API_KEY`. When `FITLOG_PROXY_SHARED_SECRET` is set, clients must send header `X-FitLog-Proxy-Secret`.

| Proxy route | Upstream |
|-------------|----------|
| `GET /v1/form-guide/search?q=&limit=` | `GET https://api.musclewiki.com/search?...` |
| `GET /v1/form-guide/exercises/:id` | `GET https://api.musclewiki.com/exercises/:id` |
| `GET /v1/form-guide/stream/videos/branded/:filename` | `GET https://api.musclewiki.com/stream/videos/branded/:filename` |

Video stream route forwards `Range` headers for AVPlayer seeking.

Returns **503** if `MUSCLEWIKI_API_KEY` is not set on the server.

Set `FITLOG_FORM_GUIDE_BASE_URL` in the iOS app to this service URL (can be the same host as `FITLOG_AI_BASE_URL`).

When `FITLOG_PROXY_SHARED_SECRET` is configured on the server, set the same value in the iOS app (`FITLOG_PROXY_SHARED_SECRET`). Requests without the header are rejected with **401**, including branded video streams (missing this header is a blank/black AVPlayer). Default rate limits: **10** chat / **30** form-guide JSON requests per IP per minute. Legacy chat also has a **300**/day IP backstop. Attested chat uses per-install / per-subscriber UTC daily quotas and returns **429** `quota_exceeded` with `Retry-After`. Video `Range` requests use a separate budget (default **300**/min). Oversized chat bodies return **400**.

See **FORM_GUIDE_SETUP.md** in the repo root for iOS configuration.
