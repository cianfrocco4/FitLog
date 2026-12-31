/**
 * FitLog backend proxy – OpenAI Chat Completions + MuscleWiki form guide.
 * Deploy to Railway, Render, Fly.io, or any Node host.
 *
 * Env:
 *   OPENAI_API_KEY              (required for /v1/chat/completions)
 *   OPENAI_MODEL                (optional) e.g. gpt-6-luna. Default: gpt-6-luna
 *   MUSCLEWIKI_API_KEY          (required for /v1/form-guide/* routes)
 *   FITLOG_PROXY_SHARED_SECRET  (required in production / when REQUIRE_PROXY_SECRET=1)
 *   REQUIRE_PROXY_SECRET        (optional) "1" to fail closed without secret even outside production
 *   CHAT_RATE_LIMIT_PER_MIN     (optional) default 10
 *   CHAT_RATE_LIMIT_PER_DAY     (optional) alias of RATE_LIMIT_CHAT_PER_DAY
 *   RATE_LIMIT_CHAT_PER_DAY     (optional) default 300 (legacy IP daily backstop)
 *   FORM_GUIDE_RATE_LIMIT_PER_MIN / `_PER_DAY` (optional) default 30 / 300
 *   FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN (optional) default 300 (AVPlayer Range requests)
 *   MAX_CHAT_TOKENS             (optional) default 2048
 *   MAX_CHAT_MESSAGES           (optional) default 28
 *   MAX_CHAT_CHARS              (optional) default 40000
 *   ALLOW_FORM_GUIDE_STREAM     (optional) "0" to disable branded video proxy (default enabled)
 *   ATTEST_MODE                 (optional) off | report | enforce. Default: off
 *   LEGACY_CHAT_UNTIL           (optional) ISO-8601 grace window for unattested chat in enforce
 *   APPLE_TEAM_ID               (required for App Attest verify/session)
 *   ATTEST_SESSION_SECRET       (required to issue/verify session JWTs)
 *   INSTALL_HASH_SALT           (required to HMAC install / subscriber ids)
 *   QUOTA_COACH_PER_DAY         (optional) default 40
 *   QUOTA_PROGRAM_PER_DAY       (optional) default 12
 *   QUOTA_OTHER_PER_DAY         (optional) default 40
 *   QUOTA_INSTALL_CHAT_PER_DAY  (optional) default 80
 *   ATTEST_ALLOW_DEV            (optional) "1" to accept appattestdevelop AAGUID
 *   ALLOW_DEV_ATTEST_BYPASS     (optional) "1" to accept X-FitLog-Debug-Attest outside production
 *   DEV_ATTEST_BYPASS_TOKEN     (required when ALLOW_DEV_ATTEST_BYPASS=1)
 *   ATTEST_RATE_LIMIT_PER_MIN   (optional) default 30 (per-IP App Attest routes)
 *   ATTEST_GLOBAL_RATE_LIMIT_PER_MIN (optional) default 300 (all App Attest routes)
 *   ATTEST_MAX_CHALLENGES       (optional) default 10000 outstanding challenges
 *   ATTEST_MAX_CHALLENGES_PER_CLIENT (optional) default 8 outstanding challenges per client
 *   FUNNEL_STATE_DIR              (optional) directory for funnel totals JSON (default ./.funnel-state)
 *   FUNNEL_MIN_UPLOADS            (optional) min uploads before emitting counts for a closed day (default 3)
 *   FUNNEL_EMIT_GRACE_DAYS        (optional) UTC days after close before emitting (default 14, matches iOS retention)
 *
 * GET  /health
 * POST /v1/funnel-counts
 * POST /v1/chat/completions
 * POST /v1/attest/challenge
 * POST /v1/attest/verify
 * POST /v1/attest/session
 * GET  /v1/form-guide/search?q=&limit=
 * GET  /v1/form-guide/exercises/:id
 * GET  /v1/form-guide/stream/videos/branded/:filename
 */

const http = require('http');
const crypto = require('crypto');
const {
  createMemoryQuotaStore,
  dayKey,
  nextUtcMidnightIso,
  secondsUntilUtcMidnight,
} = require('./quotaStore');
const {
  parseUsageFromJsonBody,
  createSseUsageTracker,
  logAiUsage,
  logAiReject,
} = require('./usageLog');
const {
  installHashFromKeyId,
  subscriberHashFromRcUser,
  verifySessionJwt,
  readBearerToken,
  timingSafeEqualStr,
} = require('./session');
const attest = require('./attest');
const {
  MAX_BODY_BYTES,
  validateFunnelCountsBody,
  recordFunnelUpload,
  getFunnelCountTotals,
  resetFunnelCountTotals,
  initFunnelCountsOnStartup,
  emitFunnelClosedDays,
  configureFunnelStoreForTests,
  readBodyLimited,
} = require('./funnelCounts');

const OPENAI_URL = 'https://api.openai.com/v1/chat/completions';
const MUSCLEWIKI_BASE = 'https://api.musclewiki.com';
const DEFAULT_MODEL = 'gpt-6-luna';
/** Coach history plus system / extra tool turns. */
const DEFAULT_MAX_CHAT_MESSAGES = 28;
const MINUTE_MS = 60_000;
const DAY_MS = 24 * 60 * 60 * 1000;
const ALLOWED_ROLES = new Set(['system', 'user', 'assistant']);
const ALLOWED_KINDS = new Set(['coachChat', 'programGeneration', 'other']);
const CORS_ALLOW_HEADERS = [
  'Content-Type',
  'Range',
  'Authorization',
  'X-FitLog-Proxy-Secret',
  'X-FitLog-AI-Kind',
  'X-FitLog-Client-Version',
  'X-FitLog-RC-User',
  'X-FitLog-Debug-Attest',
].join(', ');

function envInt(name, fallback) {
  const raw = process.env[name];
  if (raw == null || !String(raw).trim()) return fallback;
  const n = Number.parseInt(String(raw).trim(), 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function envIntAny(names, fallback) {
  for (const name of names) {
    const raw = process.env[name];
    if (raw == null || !String(raw).trim()) continue;
    const n = Number.parseInt(String(raw).trim(), 10);
    if (Number.isFinite(n) && n > 0) return n;
  }
  return fallback;
}

const MAX_CHAT_TOKENS = envInt('MAX_CHAT_TOKENS', 2048);
const MAX_CHAT_MESSAGES = envInt('MAX_CHAT_MESSAGES', DEFAULT_MAX_CHAT_MESSAGES);
const MAX_CHAT_CHARS = envInt('MAX_CHAT_CHARS', 40_000);
const CHAT_RATE_LIMIT_PER_MIN = envInt('CHAT_RATE_LIMIT_PER_MIN', 10);
const CHAT_RATE_LIMIT_PER_DAY = envIntAny(['RATE_LIMIT_CHAT_PER_DAY', 'CHAT_RATE_LIMIT_PER_DAY'], 300);
const FORM_GUIDE_RATE_LIMIT_PER_MIN = envInt('FORM_GUIDE_RATE_LIMIT_PER_MIN', 30);
const FORM_GUIDE_RATE_LIMIT_PER_DAY = envInt('FORM_GUIDE_RATE_LIMIT_PER_DAY', 300);
const FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN = envInt('FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN', 300);
const ALLOW_FORM_GUIDE_STREAM = process.env.ALLOW_FORM_GUIDE_STREAM !== '0';
const FUNNEL_COUNTS_RATE_LIMIT_PER_MIN = envInt('FUNNEL_COUNTS_RATE_LIMIT_PER_MIN', 30);

const quotaStore = createMemoryQuotaStore();

function getModel() {
  const v = process.env.OPENAI_MODEL;
  return (v && v.trim()) ? v.trim() : DEFAULT_MODEL;
}

/** gpt-6-luna (and dated snapshots) reject sampling params unless reasoning is off. */
function modelUsesLunaChatParams(model) {
  const id = String(model || '').trim().toLowerCase();
  return id === 'gpt-6-luna' || id.startsWith('gpt-6-luna-');
}

/**
 * OpenAI temperature is 0..2. Non-finite values are dropped.
 * Out-of-range numbers are clamped so a bad client cannot 400 the request.
 */
function sanitizeTemperature(value) {
  if (typeof value !== 'number' || !Number.isFinite(value)) return null;
  return Math.min(2, Math.max(0, value));
}

/** AIService JSON calls send `{ type: "json_object" }`. Anything else is dropped. */
function sanitizeResponseFormat(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  if (value.type !== 'json_object') return null;
  return { type: 'json_object' };
}

function sanitizeStream(value) {
  return value === true;
}

function requestedTokenCap(body) {
  const fromMax = body.max_tokens;
  const fromCompletion = body.max_completion_tokens;
  const requested = Number.isFinite(fromMax)
    ? fromMax
    : (Number.isFinite(fromCompletion) ? fromCompletion : 500);
  return Math.min(Math.max(1, requested), MAX_CHAT_TOKENS);
}

/**
 * Build the Chat Completions body. The client model id is ignored.
 * gpt-6-luna uses max_completion_tokens and reasoning_effort "none" so the
 * existing token budget stays on visible text and forwarded temperature is accepted.
 * Other OPENAI_MODEL overrides keep max_tokens and do not send reasoning_effort.
 * Streaming requests ask OpenAI to include the final usage chunk.
 */
function buildChatPayload(body) {
  const model = getModel();
  const maxTokens = requestedTokenCap(body);
  const payload = {
    model,
    messages: body.messages,
  };
  if (modelUsesLunaChatParams(model)) {
    payload.max_completion_tokens = maxTokens;
    payload.reasoning_effort = 'none';
  } else {
    payload.max_tokens = maxTokens;
  }
  const temperature = sanitizeTemperature(body.temperature);
  if (temperature != null) payload.temperature = temperature;
  const responseFormat = sanitizeResponseFormat(body.response_format);
  if (responseFormat) payload.response_format = responseFormat;
  if (sanitizeStream(body.stream)) {
    payload.stream = true;
    payload.stream_options = { include_usage: true };
  }
  return { payload, maxTokens, stream: payload.stream === true };
}

function getEnv(name) {
  const v = process.env[name];
  if (!v || !v.trim()) throw new Error(`Missing env: ${name}`);
  return v.trim();
}

function getOptionalEnv(name) {
  const v = process.env[name];
  return (v && v.trim()) ? v.trim() : null;
}

function requiresProxySecret() {
  if (process.env.REQUIRE_PROXY_SECRET === '1') return true;
  return process.env.NODE_ENV === 'production';
}

function attestMode() {
  const raw = (process.env.ATTEST_MODE || 'off').trim().toLowerCase();
  if (raw === 'report' || raw === 'enforce') return raw;
  return 'off';
}

function pathOnly(url) {
  if (!url) return '';
  const q = url.indexOf('?');
  return q === -1 ? url : url.slice(0, q);
}

function queryString(url) {
  if (!url) return '';
  const q = url.indexOf('?');
  return q === -1 ? '' : url.slice(q);
}

function sendJSON(res, status, payload, extraHeaders = {}) {
  res.writeHead(status, { 'Content-Type': 'application/json', ...extraHeaders });
  res.end(JSON.stringify(payload));
}

const rateBuckets = new Map();

function clientKey(req) {
  const forwarded = req.headers['x-forwarded-for'];
  if (typeof forwarded === 'string' && forwarded.length > 0) {
    return forwarded.split(',')[0].trim();
  }
  return req.socket.remoteAddress || 'unknown';
}

function normalizeIp(ip) {
  return String(ip || '').replace(/^::ffff:/i, '').trim();
}

function isPrivateOrLoopback(ip) {
  const addr = normalizeIp(ip).toLowerCase();
  if (!addr || addr === 'unknown') return false;
  if (addr === '::1' || addr === 'localhost') return true;
  if (addr.startsWith('127.') || addr.startsWith('10.') || addr.startsWith('192.168.') || addr.startsWith('169.254.')) {
    return true;
  }
  const rfc1918 = addr.match(/^172\.(\d+)\./);
  if (rfc1918) {
    const second = Number(rfc1918[1]);
    if (second >= 16 && second <= 31) return true;
  }
  return addr.startsWith('fc') || addr.startsWith('fd');
}

function forwardedHops(req) {
  const forwarded = req.headers['x-forwarded-for'];
  if (typeof forwarded !== 'string' || !forwarded.trim()) return [];
  return forwarded.split(',').map((part) => part.trim()).filter(Boolean);
}

function isTrustedProxyPeer(req) {
  if (process.env.TRUST_PROXY === '1') return true;
  if (process.env.TRUST_PROXY === '0') return false;
  return isPrivateOrLoopback(req.socket.remoteAddress);
}

/**
 * Identify the real attest client without trusting a spoofable leftmost hop.
 * Trusted proxy peers (private/loopback, or TRUST_PROXY=1) use the rightmost
 * X-Forwarded-For value appended by the edge. Direct connections ignore XFF.
 */
function attestClientKey(req) {
  const peer = req.socket.remoteAddress || 'unknown';
  if (!isTrustedProxyPeer(req)) return peer;
  const hops = forwardedHops(req);
  if (hops.length > 0) return hops[hops.length - 1];
  return peer;
}

function resetRateBuckets() {
  rateBuckets.clear();
}

function hashIP(ip) {
  return crypto.createHash('sha256').update(String(ip)).digest('hex').slice(0, 12);
}

function consumeRateLimit(key, limit, windowMs) {
  const now = Date.now();
  const bucket = rateBuckets.get(key) || { count: 0, resetAt: now + windowMs };
  if (now >= bucket.resetAt) {
    bucket.count = 0;
    bucket.resetAt = now + windowMs;
  }
  bucket.count += 1;
  rateBuckets.set(key, bucket);
  return bucket.count <= limit;
}

function currentRateCount(key, windowMs) {
  const now = Date.now();
  const bucket = rateBuckets.get(key);
  if (!bucket || now >= bucket.resetAt) return 0;
  return bucket.count;
}

function verifyProxyAuth(req, res) {
  const secret = getOptionalEnv('FITLOG_PROXY_SHARED_SECRET');
  if (!secret) {
    if (requiresProxySecret()) {
      sendJSON(res, 503, { error: 'Proxy misconfigured: FITLOG_PROXY_SHARED_SECRET required' });
      return false;
    }
    return true;
  }
  const provided = req.headers['x-fitlog-proxy-secret'];
  if (provided === secret) return true;
  sendJSON(res, 401, { error: 'Unauthorized' });
  return false;
}

function enforceRateLimits(req, res, { perMin, perDay, kind, clientId }) {
  const ip = clientId || clientKey(req);
  const minKey = `${kind}:min:${ip}`;
  const dayKeyName = `${kind}:day:${ip}`;
  if (!consumeRateLimit(minKey, perMin, MINUTE_MS)) {
    sendJSON(res, 429, { error: 'Rate limit exceeded' });
    return false;
  }
  if (perDay != null && !consumeRateLimit(dayKeyName, perDay, DAY_MS)) {
    sendJSON(res, 429, { error: 'Daily rate limit exceeded' });
    return false;
  }
  return true;
}

function headerValue(req, name) {
  const raw = req.headers[name];
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  return trimmed ? trimmed : null;
}

function readAiKind(req) {
  const raw = headerValue(req, 'x-fitlog-ai-kind');
  if (raw && ALLOWED_KINDS.has(raw)) return raw;
  return 'other';
}

function readClientVersion(req) {
  return headerValue(req, 'x-fitlog-client-version');
}

function readRcUser(req) {
  return headerValue(req, 'x-fitlog-rc-user');
}

function kindQuotaLimit(kind) {
  if (kind === 'coachChat') return envInt('QUOTA_COACH_PER_DAY', 40);
  if (kind === 'programGeneration') return envInt('QUOTA_PROGRAM_PER_DAY', 12);
  return envInt('QUOTA_OTHER_PER_DAY', 40);
}

function installChatLimit() {
  return envInt('QUOTA_INSTALL_CHAT_PER_DAY', 80);
}

function hashedInstallFromKeyId(keyId) {
  const salt = getOptionalEnv('INSTALL_HASH_SALT');
  if (!salt) return null;
  return installHashFromKeyId(keyId, salt);
}

function resolveChatAuth(req) {
  const bypassEnabled = process.env.ALLOW_DEV_ATTEST_BYPASS === '1'
    && process.env.NODE_ENV !== 'production';
  const bypassHeader = headerValue(req, 'x-fitlog-debug-attest');
  const bypassToken = getOptionalEnv('DEV_ATTEST_BYPASS_TOKEN');
  if (bypassEnabled && bypassHeader && bypassToken && timingSafeEqualStr(bypassHeader, bypassToken)) {
    const salt = getOptionalEnv('INSTALL_HASH_SALT') || 'dev-attest-bypass';
    return {
      auth: 'attested',
      install: crypto.createHmac('sha256', salt).update('dev-attest-bypass').digest('hex').slice(0, 16),
    };
  }

  const token = readBearerToken(req);
  if (token) {
    const payload = verifySessionJwt(token);
    if (payload && payload.sub) {
      return { auth: 'attested', install: payload.sub };
    }
  }
  return { auth: 'legacy', install: hashIP(clientKey(req)) };
}

function legacyChatAllowed() {
  const until = getOptionalEnv('LEGACY_CHAT_UNTIL');
  if (!until) return false;
  const ts = Date.parse(until);
  return Number.isFinite(ts) && Date.now() < ts;
}

function rejectChat(res, { status, reason, kind, auth, body, extraHeaders }) {
  logAiReject({ reason, status, kind, auth });
  sendJSON(res, status, body, extraHeaders);
}

async function reserveQuotaBuckets(buckets) {
  const reserved = [];
  for (const bucket of buckets) {
    const next = await quotaStore.increment(bucket.key);
    reserved.push(bucket.key);
    if (next > bucket.limit) {
      for (const key of reserved) await quotaStore.decrement(key);
      return { ok: false, reserved: [] };
    }
  }
  return { ok: true, reserved };
}

async function refundQuota(keys) {
  if (!keys || keys.length === 0) return;
  for (const key of keys) await quotaStore.decrement(key);
}

async function reserveAttestedQuota({ install, kind, rcUser }) {
  const kindLimit = kindQuotaLimit(kind);
  const totalLimit = installChatLimit();
  const buckets = [
    { key: dayKey(`install:${install}:${kind}`), limit: kindLimit },
    { key: dayKey(`install:${install}:total`), limit: totalLimit },
  ];
  if (rcUser && getOptionalEnv('INSTALL_HASH_SALT')) {
    const sub = subscriberHashFromRcUser(rcUser);
    buckets.push({ key: dayKey(`sub:${sub}:${kind}`), limit: kindLimit });
    buckets.push({ key: dayKey(`sub:${sub}:total`), limit: totalLimit });
  }
  return reserveQuotaBuckets(buckets);
}

function sendQuotaExceeded(res, { kind, auth }) {
  const resetAt = nextUtcMidnightIso();
  const retryAfter = String(secondsUntilUtcMidnight());
  rejectChat(res, {
    status: 429,
    reason: 'quota',
    kind,
    auth,
    extraHeaders: { 'Retry-After': retryAfter },
    body: { error: { code: 'quota_exceeded', kind, resetAt } },
  });
}

function validateChatBody(body) {
  if (!body || !Array.isArray(body.messages)) {
    return { ok: false, error: 'Missing messages array' };
  }
  if (body.messages.length === 0 || body.messages.length > MAX_CHAT_MESSAGES) {
    return { ok: false, error: `messages must contain 1–${MAX_CHAT_MESSAGES} items` };
  }
  let totalChars = 0;
  for (const msg of body.messages) {
    if (!msg || typeof msg !== 'object') {
      return { ok: false, error: 'Invalid message entry' };
    }
    if (!ALLOWED_ROLES.has(msg.role)) {
      return { ok: false, error: 'Invalid message role' };
    }
    const content = typeof msg.content === 'string' ? msg.content : JSON.stringify(msg.content ?? '');
    totalChars += content.length;
  }
  if (totalChars > MAX_CHAT_CHARS) {
    return { ok: false, error: 'Request body too large' };
  }
  return { ok: true };
}

async function forwardToOpenAI(apiKey, body, signal) {
  const built = buildChatPayload(body);
  const upstream = await fetch(OPENAI_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${apiKey}`,
    },
    body: JSON.stringify(built.payload),
    signal,
  });
  return {
    status: upstream.status,
    upstream,
    maxTokens: built.maxTokens,
    stream: built.stream,
    model: built.payload.model,
  };
}

function responseStillWritable(res) {
  return !res.destroyed && !res.writableEnded && res.writable;
}

/** Resolves on drain, or when the client has already gone away. */
function waitForDrainOrClose(res) {
  if (!responseStillWritable(res)) return Promise.resolve();
  return new Promise((resolve) => {
    const finish = () => {
      res.off('drain', finish);
      res.off('close', finish);
      res.off('error', finish);
      resolve();
    };
    res.once('drain', finish);
    res.once('close', finish);
    res.once('error', finish);
  });
}

/** Pipe an upstream body without buffering the whole SSE response. */
async function pipeUpstream(upstream, res, hooks = {}) {
  const headers = {};
  const contentType = upstream.headers.get('content-type');
  headers['Content-Type'] = contentType || 'text/event-stream';
  headers['Cache-Control'] = upstream.headers.get('cache-control') || 'no-cache';
  if (!responseStillWritable(res)) {
    upstream.body?.cancel().catch(() => {});
    return;
  }
  res.writeHead(upstream.status, headers);
  if (!upstream.body) {
    res.end();
    return;
  }
  const reader = upstream.body.getReader();
  let clientClosed = false;
  let sawFirstByte = false;
  const onClientClose = () => {
    clientClosed = true;
    reader.cancel().catch(() => {});
  };
  res.on('close', onClientClose);
  try {
    while (!clientClosed && responseStillWritable(res)) {
      const { done, value } = await reader.read();
      if (done || clientClosed || !responseStillWritable(res)) break;
      if (!value || value.byteLength === 0) continue;
      if (!sawFirstByte) {
        sawFirstByte = true;
        if (typeof hooks.onFirstByte === 'function') hooks.onFirstByte();
      }
      if (typeof hooks.onChunk === 'function') hooks.onChunk(value);
      let accepted = true;
      try {
        accepted = res.write(Buffer.from(value));
      } catch {
        break;
      }
      if (!accepted) {
        await waitForDrainOrClose(res);
        if (clientClosed || !responseStillWritable(res)) break;
      }
    }
    res.off('close', onClientClose);
    if (!clientClosed && responseStillWritable(res)) {
      res.end();
    }
  } catch (e) {
    res.off('close', onClientClose);
    if (clientClosed || res.destroyed) return;
    if (!res.headersSent) {
      sendJSON(res, 502, { error: 'Proxy error: ' + (e.message || 'Unknown') });
      return;
    }
    if (!res.writableEnded) res.destroy(e);
  } finally {
    res.off('close', onClientClose);
    reader.cancel().catch(() => {});
  }
}

async function forwardMuscleWikiGET(upstreamPath, reqQuery, req, res, options = {}) {
  const apiKey = getOptionalEnv('MUSCLEWIKI_API_KEY');
  if (!apiKey) {
    sendJSON(res, 503, { error: 'Form guide proxy not configured: missing MUSCLEWIKI_API_KEY' });
    return;
  }

  const upstreamURL = `${MUSCLEWIKI_BASE}${upstreamPath}${reqQuery}`;
  const headers = { 'X-API-Key': apiKey };
  if (req.headers.range) {
    headers.Range = req.headers.range;
  }

  const method = req.method === 'HEAD' ? 'HEAD' : 'GET';

  try {
    const upstream = await fetch(upstreamURL, { method, headers });
    const responseHeaders = {};
    const contentType = upstream.headers.get('content-type');
    if (contentType) {
      responseHeaders['Content-Type'] = contentType;
    } else if (options.stream) {
      responseHeaders['Content-Type'] = 'video/mp4';
    }
    const contentLength = upstream.headers.get('content-length');
    if (contentLength) responseHeaders['Content-Length'] = contentLength;
    const acceptRanges = upstream.headers.get('accept-ranges');
    if (acceptRanges) {
      responseHeaders['Accept-Ranges'] = acceptRanges;
    } else if (options.stream) {
      responseHeaders['Accept-Ranges'] = 'bytes';
    }
    const contentRange = upstream.headers.get('content-range');
    if (contentRange) responseHeaders['Content-Range'] = contentRange;

    res.writeHead(upstream.status, responseHeaders);

    if (req.method === 'HEAD') {
      res.end();
      return;
    }

    if (!upstream.body) {
      res.end();
      return;
    }

    const reader = upstream.body.getReader();
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      res.write(Buffer.from(value));
    }
    res.end();
  } catch (e) {
    sendJSON(res, 502, { error: 'Form guide proxy error: ' + (e.message || 'Unknown') });
  }
}

function logProxyCall({ kind, req, status }) {
  const ipHash = hashIP(clientKey(req));
  console.log(`[proxy] kind=${kind} status=${status} ip=${ipHash}`);
}

async function readJsonBody(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return JSON.parse(Buffer.concat(chunks).toString());
}

async function handleChatCompletions(req, res) {
  const kind = readAiKind(req);
  const clientVer = readClientVersion(req);
  const rcUser = readRcUser(req);
  const mode = attestMode();
  const resolved = resolveChatAuth(req);

  if (!verifyProxyAuth(req, res)) return;

  if (mode === 'enforce' && resolved.auth !== 'attested' && !legacyChatAllowed()) {
    rejectChat(res, {
      status: 401,
      reason: 'attest',
      kind,
      auth: resolved.auth,
      body: { error: { code: 'attest_required', message: 'App Attest session required' } },
    });
    return;
  }

  if (!enforceRateLimits(req, res, {
    perMin: CHAT_RATE_LIMIT_PER_MIN,
    perDay: resolved.auth === 'legacy' ? CHAT_RATE_LIMIT_PER_DAY : null,
    kind: 'chat',
  })) {
    logAiReject({ reason: 'ratelimit', status: 429, kind, auth: resolved.auth });
    return;
  }

  let apiKey;
  try {
    apiKey = getEnv('OPENAI_API_KEY');
  } catch (e) {
    sendJSON(res, 500, { error: 'Server misconfigured: ' + e.message });
    return;
  }

  let body;
  try {
    body = await readJsonBody(req);
  } catch {
    rejectChat(res, {
      status: 400,
      reason: 'validation',
      kind,
      auth: resolved.auth,
      body: { error: 'Invalid JSON' },
    });
    return;
  }

  const validation = validateChatBody(body);
  if (!validation.ok) {
    rejectChat(res, {
      status: 400,
      reason: 'validation',
      kind,
      auth: resolved.auth,
      body: { error: validation.error },
    });
    return;
  }

  let reservedKeys = [];
  if (resolved.auth === 'attested') {
    const reserved = await reserveAttestedQuota({
      install: resolved.install,
      kind,
      rcUser,
    });
    if (!reserved.ok) {
      sendQuotaExceeded(res, { kind, auth: resolved.auth });
      return;
    }
    reservedKeys = reserved.reserved;
  }

  const abortController = new AbortController();
  const onClientClose = () => {
    if (!res.writableEnded) {
      abortController.abort();
    }
  };
  res.once('close', onClientClose);

  const started = Date.now();
  let ttfbMs = null;
  try {
    if (!responseStillWritable(res)) {
      await refundQuota(reservedKeys);
      reservedKeys = [];
      return;
    }
    const forwarded = await forwardToOpenAI(apiKey, body, abortController.signal);
    if (forwarded.status >= 500) {
      await refundQuota(reservedKeys);
      reservedKeys = [];
    }
    if (forwarded.stream) {
      const tracker = createSseUsageTracker();
      await pipeUpstream(forwarded.upstream, res, {
        onFirstByte: () => {
          if (ttfbMs == null) ttfbMs = Date.now() - started;
        },
        onChunk: (chunk) => tracker.push(chunk),
      });
      const usage = tracker.finish();
      logAiUsage({
        kind,
        stream: true,
        model: forwarded.model,
        status: forwarded.status,
        latency_ms: Date.now() - started,
        ttfb_ms: ttfbMs,
        usage,
        install: resolved.install,
        auth: resolved.auth,
        quota_store: quotaStore.kind,
        client_ver: clientVer,
      });
      return;
    }
    const openaiBody = await forwarded.upstream.text();
    ttfbMs = Date.now() - started;
    if (!responseStillWritable(res)) return;
    const contentType = forwarded.upstream.headers.get('content-type') || 'application/json';
    res.writeHead(forwarded.status, { 'Content-Type': contentType });
    res.end(openaiBody);
    logAiUsage({
      kind,
      stream: false,
      model: forwarded.model,
      status: forwarded.status,
      latency_ms: Date.now() - started,
      ttfb_ms: ttfbMs,
      usage: parseUsageFromJsonBody(openaiBody),
      install: resolved.install,
      auth: resolved.auth,
      quota_store: quotaStore.kind,
      client_ver: clientVer,
    });
  } catch (e) {
    const clientGone = abortController.signal.aborted || !responseStillWritable(res);
    // Spec: refund only on upstream/proxy failure. A client abort still consumed a forwarded call.
    if (!clientGone) {
      await refundQuota(reservedKeys);
      reservedKeys = [];
    }
    if (clientGone) {
      return;
    }
    if (res.headersSent) {
      res.destroy(e);
      return;
    }
    logAiUsage({
      kind,
      stream: false,
      model: getModel(),
      status: 502,
      latency_ms: Date.now() - started,
      ttfb_ms: ttfbMs,
      usage: null,
      install: resolved.install,
      auth: resolved.auth,
      quota_store: quotaStore.kind,
      client_ver: clientVer,
    });
    sendJSON(res, 502, { error: 'Proxy error: ' + (e.message || 'Unknown') });
  } finally {
    res.off('close', onClientClose);
  }
}

function attestRateLimitPerMin() {
  return envInt('ATTEST_RATE_LIMIT_PER_MIN', 30);
}

function enforceAttestRateLimit(req, res) {
  const clientId = attestClientKey(req);
  const perMin = attestRateLimitPerMin();
  const clientBucket = `attest:min:${clientId}`;
  if (currentRateCount(clientBucket, MINUTE_MS) >= perMin) {
    sendJSON(res, 429, { error: 'Rate limit exceeded' });
    return false;
  }
  consumeRateLimit(clientBucket, perMin, MINUTE_MS);

  const globalLimit = envInt('ATTEST_GLOBAL_RATE_LIMIT_PER_MIN', 300);
  if (!consumeRateLimit('attest:global:min', globalLimit, MINUTE_MS)) {
    sendJSON(res, 429, { error: 'Rate limit exceeded' });
    return false;
  }
  return true;
}

async function handleAttestChallenge(req, res) {
  if (!verifyProxyAuth(req, res)) return;
  if (!enforceAttestRateLimit(req, res)) return;
  let body;
  try {
    body = await readJsonBody(req);
  } catch {
    sendJSON(res, 400, { error: 'Invalid JSON' });
    return;
  }
  try {
    const issued = attest.issueChallenge(body && body.purpose, attestClientKey(req));
    sendJSON(res, 200, issued);
  } catch (e) {
    sendJSON(res, e.status || 400, { error: e.message || 'Invalid challenge request' });
  }
}

async function handleAttestVerify(req, res) {
  if (!verifyProxyAuth(req, res)) return;
  if (!enforceAttestRateLimit(req, res)) return;
  let body;
  try {
    body = await readJsonBody(req);
  } catch {
    sendJSON(res, 400, { error: 'Invalid JSON' });
    return;
  }
  try {
    const result = attest.verifyAttestation({
      keyId: body && body.keyId,
      attestation: body && body.attestation,
      challenge: body && body.challenge,
    });
    sendJSON(res, 200, { ok: true, keyId: result.keyId });
  } catch (e) {
    sendJSON(res, e.status || 400, { error: e.message || 'Attestation verification failed' });
  }
}

async function handleAttestSession(req, res) {
  if (!verifyProxyAuth(req, res)) return;
  if (!enforceAttestRateLimit(req, res)) return;
  let body;
  try {
    body = await readJsonBody(req);
  } catch {
    sendJSON(res, 400, { error: 'Invalid JSON' });
    return;
  }
  try {
    const result = attest.verifySession({
      keyId: body && body.keyId,
      assertion: body && body.assertion,
      challenge: body && body.challenge,
    });
    sendJSON(res, 200, result);
  } catch (e) {
    sendJSON(res, e.status || 400, { error: e.message || 'Assertion verification failed' });
  }
}

const FORM_GUIDE_SEARCH_PATH = '/v1/form-guide/search';
const FORM_GUIDE_EXERCISE_PREFIX = '/v1/form-guide/exercises/';
const FORM_GUIDE_STREAM_PREFIX = '/v1/form-guide/stream/videos/branded/';

function isFormGuideRoute(path) {
  return path === FORM_GUIDE_SEARCH_PATH
    || path.startsWith(FORM_GUIDE_EXERCISE_PREFIX)
    || path.startsWith(FORM_GUIDE_STREAM_PREFIX);
}

function isKnownProxyRoute(method, path) {
  if (path === '/health' || path === '/') {
    return method === 'GET' || method === 'HEAD';
  }
  if ((method === 'GET' || method === 'HEAD') && isFormGuideRoute(path)) {
    return true;
  }
  if (method === 'POST') {
    return path === '/v1/chat/completions'
      || path === '/v1/funnel-counts'
      || path === '/v1/attest/challenge'
      || path === '/v1/attest/verify'
      || path === '/v1/attest/session';
  }
  return false;
}

async function handleFunnelCounts(req, res) {
  if (!verifyProxyAuth(req, res)) return;
  // Global in-memory cap. This route never reads or logs the client IP.
  if (!consumeRateLimit('funnel-counts:min', FUNNEL_COUNTS_RATE_LIMIT_PER_MIN, MINUTE_MS)) {
    sendJSON(res, 429, { error: 'Rate limit exceeded' });
    return;
  }
  let raw;
  try {
    raw = await readBodyLimited(req, MAX_BODY_BYTES);
  } catch (err) {
    if (err && err.code === 'OVERSIZE') {
      sendJSON(res, 400, { error: 'Payload too large' });
      return;
    }
    sendJSON(res, 400, { error: 'Invalid body' });
    return;
  }
  let parsed;
  try {
    parsed = JSON.parse(raw.toString('utf8') || 'null');
  } catch {
    sendJSON(res, 400, { error: 'Invalid body' });
    return;
  }
  const validated = validateFunnelCountsBody(parsed);
  if (!validated.ok) {
    sendJSON(res, 400, { error: validated.error });
    return;
  }
  await recordFunnelUpload(validated.payload);
  sendJSON(res, 200, { ok: true });
}

function handleFormGuideRoute(path, reqQuery, req, res) {
  if (!isFormGuideRoute(path)) return false;
  if (!verifyProxyAuth(req, res)) return true;

  const searchPrefix = FORM_GUIDE_SEARCH_PATH;
  const exercisePrefix = FORM_GUIDE_EXERCISE_PREFIX;
  const streamPrefix = FORM_GUIDE_STREAM_PREFIX;
  const isStream = path.startsWith(streamPrefix);

  if (isStream) {
    // AVPlayer issues many Range requests per clip; do not share the JSON API budget.
    if (!enforceRateLimits(req, res, {
      perMin: FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN,
      perDay: FORM_GUIDE_STREAM_RATE_LIMIT_PER_MIN * 24,
      kind: 'form-stream',
    })) return true;
  } else if (!enforceRateLimits(req, res, {
    perMin: FORM_GUIDE_RATE_LIMIT_PER_MIN,
    perDay: FORM_GUIDE_RATE_LIMIT_PER_DAY,
    kind: 'form',
  })) {
    return true;
  }

  if (path === searchPrefix) {
    logProxyCall({ kind: 'form-search', req, status: 200 });
    forwardMuscleWikiGET('/search', reqQuery, req, res);
    return true;
  }

  if (path.startsWith(exercisePrefix)) {
    const id = path.slice(exercisePrefix.length);
    if (!/^\d+$/.test(id)) {
      sendJSON(res, 400, { error: 'Invalid exercise id' });
      return true;
    }
    logProxyCall({ kind: 'form-exercise', req, status: 200 });
    forwardMuscleWikiGET(`/exercises/${id}`, '', req, res);
    return true;
  }

  if (isStream) {
    if (!ALLOW_FORM_GUIDE_STREAM) {
      sendJSON(res, 404, { error: 'Video streaming disabled' });
      return true;
    }
    const filename = decodeURIComponent(path.slice(streamPrefix.length));
    if (!filename || filename.includes('/') || filename.includes('..')) {
      sendJSON(res, 400, { error: 'Invalid stream filename' });
      return true;
    }
    logProxyCall({ kind: 'form-stream', req, status: 200 });
    forwardMuscleWikiGET(`/stream/videos/branded/${filename}`, '', req, res, { stream: true });
    return true;
  }

  return false;
}

function createServer() {
  return http.createServer(async (req, res) => {
    // iOS clients do not need browser CORS; keep preflight minimal without wide-open *.
    res.setHeader('Access-Control-Allow-Methods', 'GET, HEAD, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', CORS_ALLOW_HEADERS);

    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const path = pathOnly(req.url);
    const reqQuery = queryString(req.url);

    // Unknown paths and methods 404 before secret / App Attest checks so
    // scanner probes do not fill logs with 401s.
    if (!isKnownProxyRoute(req.method, path)) {
      sendJSON(res, 404, { error: 'Not found' });
      return;
    }

    if (path === '/health' || path === '/') {
      if (req.method === 'GET' || req.method === 'HEAD') {
        const secret = getOptionalEnv('FITLOG_PROXY_SHARED_SECRET');
        const payload = {
          ok: true,
          service: 'fitlog-proxy',
          formGuide: getOptionalEnv('MUSCLEWIKI_API_KEY') != null,
          authRequired: secret != null || requiresProxySecret(),
          streamEnabled: ALLOW_FORM_GUIDE_STREAM,
        };
        res.writeHead(200, { 'Content-Type': 'application/json' });
        if (req.method === 'GET') {
          res.end(JSON.stringify(payload));
        } else {
          res.end();
        }
        return;
      }
    }

    if ((req.method === 'GET' || req.method === 'HEAD') && handleFormGuideRoute(path, reqQuery, req, res)) {
      return;
    }

    if (req.method === 'POST' && path === '/v1/funnel-counts') {
      await handleFunnelCounts(req, res);
      return;
    }

    if (req.method === 'POST' && path === '/v1/chat/completions') {
      await handleChatCompletions(req, res);
      return;
    }

    if (req.method === 'POST' && path === '/v1/attest/challenge') {
      await handleAttestChallenge(req, res);
      return;
    }
    if (req.method === 'POST' && path === '/v1/attest/verify') {
      await handleAttestVerify(req, res);
      return;
    }
    if (req.method === 'POST' && path === '/v1/attest/session') {
      await handleAttestSession(req, res);
      return;
    }

    sendJSON(res, 404, { error: 'Not found' });
  });
}

if (require.main === module) {
  initFunnelCountsOnStartup();
  const server = createServer();
  const port = process.env.PORT || 3000;
  server.listen(port, () => {
    console.log('FitLog proxy listening on port', port);
    if (requiresProxySecret() && !getOptionalEnv('FITLOG_PROXY_SHARED_SECRET')) {
      console.warn('[proxy] WARNING: production/REQUIRE_PROXY_SECRET set but FITLOG_PROXY_SHARED_SECRET is missing — protected routes return 503');
    }
  });
}

module.exports = {
  createServer,
  buildChatPayload,
  validateChatBody,
  getModel,
  DEFAULT_MODEL,
  DEFAULT_MAX_CHAT_MESSAGES,
  quotaStore,
  hashedInstallFromKeyId,
  resetRateBuckets,
  attestClientKey,
  isTrustedProxyPeer,
  getFunnelCountTotals,
  resetFunnelCountTotals,
  emitFunnelClosedDays,
  configureFunnelStoreForTests,
};
