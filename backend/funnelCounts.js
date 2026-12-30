/**
 * Anonymous daily paywall funnel totals.
 * Accepts only { day, app_version, counts }. Stores running totals in memory.
 * No request IP, headers, or identifiers are logged.
 */

const MAX_BODY_BYTES = 4096;
const MAX_COUNT = 10_000;
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;
const APP_VERSION_RE = /^\d{1,2}\.\d{1,2}$/;

const BARE_KEYS = new Set([
  'paywall_shown',
  'purchase_started',
  'purchase_pending',
  'purchase_failed',
  'purchase_cancelled',
  'trial_started',
]);

const VALUE_KEYS = {
  paywall_products_loaded: new Set(['both', 'partial', 'none', 'error']),
  paywall_plan_selected: new Set(['monthly', 'annual']),
  paywall_purchase_cta_state: new Set(['true', 'false']),
};

const ALLOWED_TOP_LEVEL = new Set(['day', 'app_version', 'counts']);

/** @type {Map<string, Record<string, number>>} */
const totals = new Map();

function totalsKey(day, appVersion) {
  return `${day}|${appVersion}`;
}

function isAllowedCountKey(key) {
  if (typeof key !== 'string') return false;
  if (BARE_KEYS.has(key)) return true;
  const idx = key.indexOf(':');
  if (idx <= 0 || idx === key.length - 1) return false;
  const event = key.slice(0, idx);
  const value = key.slice(idx + 1);
  const allowed = VALUE_KEYS[event];
  return Boolean(allowed && allowed.has(value));
}

function isValidUtcDay(day) {
  if (typeof day !== 'string' || !DAY_RE.test(day)) return false;
  const [year, month, date] = day.split('-').map((part) => Number.parseInt(part, 10));
  const utc = new Date(Date.UTC(year, month - 1, date));
  return utc.getUTCFullYear() === year
    && utc.getUTCMonth() === month - 1
    && utc.getUTCDate() === date;
}

function clampCount(value) {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0) return null;
  return Math.min(MAX_COUNT, value);
}

/**
 * @returns {{ ok: true, payload: { day: string, app_version: string, counts: Record<string, number> } } | { ok: false, error: string }}
 */
function validateFunnelCountsBody(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return { ok: false, error: 'Invalid body' };
  }
  for (const key of Object.keys(body)) {
    if (!ALLOWED_TOP_LEVEL.has(key)) {
      return { ok: false, error: 'Unknown key' };
    }
  }
  if (!isValidUtcDay(body.day)) {
    return { ok: false, error: 'Invalid day' };
  }
  if (typeof body.app_version !== 'string' || !APP_VERSION_RE.test(body.app_version)) {
    return { ok: false, error: 'Invalid app_version' };
  }
  if (!body.counts || typeof body.counts !== 'object' || Array.isArray(body.counts)) {
    return { ok: false, error: 'Invalid counts' };
  }
  const counts = {};
  const keys = Object.keys(body.counts);
  if (keys.length === 0) {
    return { ok: false, error: 'Invalid counts' };
  }
  for (const key of keys) {
    if (!isAllowedCountKey(key)) {
      return { ok: false, error: 'Unknown count key' };
    }
    const clamped = clampCount(body.counts[key]);
    if (clamped == null) {
      return { ok: false, error: 'Invalid count value' };
    }
    counts[key] = clamped;
  }
  return {
    ok: true,
    payload: {
      day: body.day,
      app_version: body.app_version,
      counts,
    },
  };
}

function addToTotals(payload) {
  const key = totalsKey(payload.day, payload.app_version);
  const current = totals.get(key) || {};
  for (const [countKey, value] of Object.entries(payload.counts)) {
    current[countKey] = (current[countKey] || 0) + value;
  }
  totals.set(key, current);
  return { ...current };
}

function getFunnelCountTotals() {
  const snapshot = {};
  for (const [key, counts] of totals.entries()) {
    snapshot[key] = { ...counts };
  }
  return snapshot;
}

function resetFunnelCountTotals() {
  totals.clear();
}

/**
 * Mark a new process lifetime. In-memory totals start at zero after this line.
 */
function logFunnelCountsReset() {
  console.log('funnel_counts_reset');
}

/**
 * Emit combined running totals for a day|app_version (no request/batch metadata).
 * Counts cover accepted batches since the latest funnel_counts_reset.
 * @param {{ day: string, app_version: string, counts: Record<string, number> }} entry
 */
function logFunnelCountsTotal(entry) {
  console.log(`funnel_counts_total ${JSON.stringify({
    day: entry.day,
    app_version: entry.app_version,
    counts: entry.counts,
  })}`);
}

async function readBodyLimited(req, maxBytes = MAX_BODY_BYTES) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > maxBytes) {
      const err = new Error('oversize');
      err.code = 'OVERSIZE';
      throw err;
    }
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

module.exports = {
  MAX_BODY_BYTES,
  MAX_COUNT,
  validateFunnelCountsBody,
  addToTotals,
  getFunnelCountTotals,
  resetFunnelCountTotals,
  logFunnelCountsReset,
  logFunnelCountsTotal,
  readBodyLimited,
  isAllowedCountKey,
};
