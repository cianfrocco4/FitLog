/**
 * Anonymous daily paywall funnel totals.
 * Accepts only { day, app_version, counts }. Persists combined totals per UTC day|app_version.
 * No request IP, headers, identifiers, or per-upload log lines.
 */

const fs = require('fs');
const path = require('path');

const MAX_BODY_BYTES = 4096;
const MAX_COUNT = 10_000;
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;
const APP_VERSION_RE = /^\d{1,2}\.\d{1,2}$/;
const DEFAULT_STATE_DIR = './.funnel-state';
const STATE_FILENAME = 'state.json';
const EMIT_INTERVAL_MS = 15 * 60 * 1000;
const RETENTION_DAYS = 7;
/** Default matches iOS `FunnelDailyAggregator.maxRetainedDays` (14 UTC buckets). */
const DEFAULT_EMIT_GRACE_DAYS = 14;
const DAY_MS = 24 * 60 * 60 * 1000;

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

function envInt(name, fallback) {
  const raw = process.env[name];
  if (raw == null || !String(raw).trim()) return fallback;
  const n = Number.parseInt(String(raw).trim(), 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function envNonNegativeInt(name, fallback) {
  const raw = process.env[name];
  if (raw == null || !String(raw).trim()) return fallback;
  const n = Number.parseInt(String(raw).trim(), 10);
  return Number.isFinite(n) && n >= 0 ? n : fallback;
}

function totalsKey(day, appVersion) {
  return `${day}|${appVersion}`;
}

function parseTotalsKey(key) {
  const idx = key.indexOf('|');
  if (idx <= 0) return null;
  return { day: key.slice(0, idx), app_version: key.slice(idx + 1) };
}

function formatUtcDay(date) {
  const y = date.getUTCFullYear();
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function utcDayToMs(day) {
  const [year, month, date] = day.split('-').map((part) => Number.parseInt(part, 10));
  return Date.UTC(year, month - 1, date);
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

function logFunnelCountsDaily(payload) {
  console.log(`funnel_counts_daily ${JSON.stringify(payload)}`);
}

class FunnelCountsStore {
  /**
   * @param {{ stateDir: string, minUploads?: number, emitGraceDays?: number, now?: () => Date }} options
   */
  constructor(options) {
    this.stateDir = options.stateDir;
    this.statePath = path.join(this.stateDir, STATE_FILENAME);
    this.minUploads = options.minUploads ?? envInt('FUNNEL_MIN_UPLOADS', 3);
    this.emitGraceDays = options.emitGraceDays ?? envNonNegativeInt(
      'FUNNEL_EMIT_GRACE_DAYS',
      DEFAULT_EMIT_GRACE_DAYS,
    );
    this.now = options.now ?? (() => new Date());
    /** @type {{ keys: Record<string, { counts: Record<string, number>, uploads: number, emitted: boolean }> }} */
    this.state = { keys: {} };
    this.writeChain = Promise.resolve();
    this.emitTimer = null;
  }

  initSync() {
    fs.mkdirSync(this.stateDir, { recursive: true });
    this.loadSync();
  }

  loadSync() {
    try {
      if (!fs.existsSync(this.statePath)) return;
      const raw = fs.readFileSync(this.statePath, 'utf8');
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === 'object' && parsed.keys && typeof parsed.keys === 'object') {
        this.state = { keys: parsed.keys };
      }
    } catch {
      this.state = { keys: {} };
    }
  }

  startBackgroundEmitter() {
    this.emitClosedDaysSync();
    this.emitTimer = setInterval(() => {
      this.emitClosedDaysSync();
    }, EMIT_INTERVAL_MS);
    if (typeof this.emitTimer.unref === 'function') {
      this.emitTimer.unref();
    }
  }

  stopBackgroundEmitter() {
    if (this.emitTimer) {
      clearInterval(this.emitTimer);
      this.emitTimer = null;
    }
  }

  currentUtcDay() {
    return formatUtcDay(this.now());
  }

  isDayClosed(day) {
    return day < this.currentUtcDay();
  }

  /** True when the UTC day has ended and the emit grace window has passed. */
  isReadyToEmit(day) {
    return this.isDayClosed(day) && this.daysSince(day) > this.emitGraceDays;
  }

  daysSince(day) {
    const currentMs = utcDayToMs(this.currentUtcDay());
    const dayMs = utcDayToMs(day);
    return Math.floor((currentMs - dayMs) / DAY_MS);
  }

  enqueue(task) {
    const next = this.writeChain.then(() => task());
    this.writeChain = next.catch(() => {});
    return next;
  }

  async persistAtomic() {
    await fs.promises.mkdir(this.stateDir, { recursive: true });
    const tmp = path.join(
      this.stateDir,
      `.state.${process.pid}.${Date.now()}.tmp`,
    );
    const body = JSON.stringify(this.state);
    await fs.promises.writeFile(tmp, body, 'utf8');
    const fh = await fs.promises.open(tmp, 'r');
    try {
      await fh.sync();
    } finally {
      await fh.close();
    }
    await fs.promises.rename(tmp, this.statePath);
  }

  mergePayloadIntoKey(key, payload) {
    const entry = this.state.keys[key] || {
      counts: {},
      uploads: 0,
      emitted: false,
    };
    for (const [countKey, value] of Object.entries(payload.counts)) {
      entry.counts[countKey] = (entry.counts[countKey] || 0) + value;
    }
    entry.uploads += 1;
    this.state.keys[key] = entry;
    return { ...entry.counts };
  }

  /**
   * Accept a validated batch: update combined totals only (no logging).
   */
  async recordUpload(payload) {
    return this.enqueue(async () => {
      const key = totalsKey(payload.day, payload.app_version);
      const existing = this.state.keys[key];
      if (existing?.emitted) {
        return { ...existing.counts };
      }
      const combined = this.mergePayloadIntoKey(key, payload);
      await this.persistAtomic();
      return combined;
    });
  }

  emitClosedDaysSync() {
    let dirty = false;
    const toPrune = [];
    for (const [key, entry] of Object.entries(this.state.keys)) {
      const parsed = parseTotalsKey(key);
      if (!parsed) continue;
      const { day, app_version } = parsed;
      if (!entry.emitted && this.isReadyToEmit(day)) {
        if (entry.uploads < this.minUploads) {
          logFunnelCountsDaily({ day, app_version, suppressed: true });
        } else {
          logFunnelCountsDaily({ day, app_version, counts: { ...entry.counts } });
        }
        entry.emitted = true;
        dirty = true;
      }
      if (entry.emitted && this.daysSince(day) > this.emitGraceDays + RETENTION_DAYS) {
        toPrune.push(key);
      }
    }
    for (const key of toPrune) {
      delete this.state.keys[key];
      dirty = true;
    }
    if (dirty) {
      try {
        fs.mkdirSync(this.stateDir, { recursive: true });
        const tmp = path.join(
          this.stateDir,
          `.state.${process.pid}.${Date.now()}.tmp`,
        );
        fs.writeFileSync(tmp, JSON.stringify(this.state), 'utf8');
        const fh = fs.openSync(tmp, 'r');
        try {
          fs.fsyncSync(fh);
        } finally {
          fs.closeSync(fh);
        }
        fs.renameSync(tmp, this.statePath);
      } catch {
        // Best-effort; uploads are already persisted.
      }
    }
  }

  resetForTests() {
    this.state = { keys: {} };
    try {
      if (fs.existsSync(this.statePath)) fs.unlinkSync(this.statePath);
    } catch {
      // ignore
    }
  }

  getTotalsSnapshot() {
    const snapshot = {};
    for (const [key, entry] of Object.entries(this.state.keys)) {
      snapshot[key] = { ...entry.counts };
    }
    return snapshot;
  }

  getKeyEntry(key) {
    const entry = this.state.keys[key];
    if (!entry) return null;
    return {
      counts: { ...entry.counts },
      uploads: entry.uploads,
      emitted: entry.emitted,
    };
  }
}

/** @type {FunnelCountsStore | null} */
let runtime = null;

function getFunnelRuntime() {
  if (!runtime) {
    runtime = new FunnelCountsStore({
      stateDir: process.env.FUNNEL_STATE_DIR || DEFAULT_STATE_DIR,
      minUploads: envInt('FUNNEL_MIN_UPLOADS', 3),
    });
    runtime.initSync();
  }
  return runtime;
}

function initFunnelCountsOnStartup() {
  const rt = getFunnelRuntime();
  rt.startBackgroundEmitter();
}

/**
 * @param {{ stateDir: string, minUploads?: number, emitGraceDays?: number, now?: () => Date }} options
 */
function configureFunnelStoreForTests(options) {
  if (runtime) runtime.stopBackgroundEmitter();
  runtime = new FunnelCountsStore(options);
  runtime.initSync();
  return runtime;
}

function resetFunnelCountTotals() {
  getFunnelRuntime().resetForTests();
}

function getFunnelCountTotals() {
  return getFunnelRuntime().getTotalsSnapshot();
}

async function recordFunnelUpload(payload) {
  return getFunnelRuntime().recordUpload(payload);
}

function emitFunnelClosedDays() {
  getFunnelRuntime().emitClosedDaysSync();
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
  DEFAULT_EMIT_GRACE_DAYS,
  validateFunnelCountsBody,
  getFunnelCountTotals,
  resetFunnelCountTotals,
  recordFunnelUpload,
  emitFunnelClosedDays,
  initFunnelCountsOnStartup,
  configureFunnelStoreForTests,
  getFunnelRuntime,
  FunnelCountsStore,
  readBodyLimited,
  isAllowedCountKey,
  logFunnelCountsDaily,
  totalsKey,
  formatUtcDay,
};