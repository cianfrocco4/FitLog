/**
 * Structured AI usage / rejection logs. Never include prompt text, response
 * text, raw IP, or a raw RevenueCat user id.
 */

const EMPTY_USAGE = Object.freeze({
  prompt_tokens: null,
  cached_tokens: null,
  cache_write_tokens: null,
  completion_tokens: null,
  reasoning_tokens: null,
});

function nowIso() {
  return new Date().toISOString();
}

function emit(record) {
  console.log(JSON.stringify(record));
}

function parseUsageObject(usage) {
  if (!usage || typeof usage !== 'object') return { ...EMPTY_USAGE };
  const promptDetails = usage.prompt_tokens_details && typeof usage.prompt_tokens_details === 'object'
    ? usage.prompt_tokens_details
    : {};
  const completionDetails = usage.completion_tokens_details && typeof usage.completion_tokens_details === 'object'
    ? usage.completion_tokens_details
    : {};
  const num = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : null);
  return {
    prompt_tokens: num(usage.prompt_tokens),
    cached_tokens: num(promptDetails.cached_tokens),
    cache_write_tokens: num(promptDetails.cache_write_tokens),
    completion_tokens: num(usage.completion_tokens),
    reasoning_tokens: num(completionDetails.reasoning_tokens),
  };
}

function parseUsageFromJsonBody(text) {
  if (!text || typeof text !== 'string') return { ...EMPTY_USAGE };
  try {
    const parsed = JSON.parse(text);
    return parseUsageObject(parsed && parsed.usage);
  } catch {
    return { ...EMPTY_USAGE };
  }
}

/**
 * Incremental SSE inspector. Call `push` with each forwarded chunk, then
 * `finish` after the stream ends. Does not buffer the full response.
 */
function createSseUsageTracker() {
  let leftover = '';
  let usage = { ...EMPTY_USAGE };

  function considerEvent(raw) {
    const lines = raw.split(/\r?\n/);
    for (const line of lines) {
      if (!line.startsWith('data:')) continue;
      const data = line.slice(5).trim();
      if (!data || data === '[DONE]') continue;
      try {
        const parsed = JSON.parse(data);
        if (parsed && parsed.usage) {
          usage = parseUsageObject(parsed.usage);
        }
      } catch {
        // Ignore non-JSON SSE payloads; forwarding is unaffected.
      }
    }
  }

  return {
    push(chunk) {
      leftover += Buffer.isBuffer(chunk)
        ? chunk.toString('utf8')
        : Buffer.from(chunk).toString('utf8');
      const parts = leftover.split(/\n\n/);
      leftover = parts.pop() || '';
      for (const part of parts) considerEvent(part);
    },
    finish() {
      if (leftover.trim()) considerEvent(leftover);
      leftover = '';
      return { ...usage };
    },
    snapshot() {
      return { ...usage };
    },
  };
}

function logAiUsage({
  kind,
  stream,
  model,
  status,
  latency_ms,
  ttfb_ms,
  usage,
  install,
  auth,
  quota_store,
  client_ver,
}) {
  const tokens = usage && typeof usage === 'object' ? usage : EMPTY_USAGE;
  emit({
    evt: 'ai_usage',
    ts: nowIso(),
    kind: kind || 'other',
    stream: stream === true,
    model: model || null,
    status: status == null ? null : status,
    latency_ms: latency_ms == null ? null : latency_ms,
    ttfb_ms: ttfb_ms == null ? null : ttfb_ms,
    prompt_tokens: tokens.prompt_tokens ?? null,
    cached_tokens: tokens.cached_tokens ?? null,
    cache_write_tokens: tokens.cache_write_tokens ?? null,
    completion_tokens: tokens.completion_tokens ?? null,
    reasoning_tokens: tokens.reasoning_tokens ?? null,
    install: install || null,
    auth: auth || 'legacy',
    quota_store: quota_store || 'memory',
    client_ver: client_ver || null,
  });
}

function logAiReject({ reason, status, kind, auth }) {
  emit({
    evt: 'ai_reject',
    ts: nowIso(),
    reason: reason || 'validation',
    status: status == null ? null : status,
    kind: kind || 'other',
    auth: auth || 'legacy',
  });
}

module.exports = {
  EMPTY_USAGE,
  parseUsageObject,
  parseUsageFromJsonBody,
  createSseUsageTracker,
  logAiUsage,
  logAiReject,
};
