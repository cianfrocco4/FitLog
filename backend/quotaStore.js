/**
 * In-memory daily quota store. Default for $0-spend deploys (quota_store: "memory").
 * The interface is async so a Redis/KV adapter can be plugged in later without
 * changing callers. No ioredis (or other paid store) is required at runtime.
 *
 * Keys include the UTC calendar day and expire automatically after that day.
 */

const DAY_MS = 24 * 60 * 60 * 1000;

function utcDayStamp(now = Date.now()) {
  return new Date(now).toISOString().slice(0, 10);
}

function nextUtcMidnightMs(now = Date.now()) {
  const d = new Date(now);
  return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + 1, 0, 0, 0, 0);
}

function nextUtcMidnightIso(now = Date.now()) {
  return new Date(nextUtcMidnightMs(now)).toISOString();
}

function secondsUntilUtcMidnight(now = Date.now()) {
  return Math.max(1, Math.ceil((nextUtcMidnightMs(now) - now) / 1000));
}

function dayKey(prefix, now = Date.now()) {
  return `${utcDayStamp(now)}:${prefix}`;
}

class MemoryQuotaStore {
  constructor() {
    /** @type {Map<string, { value: number, day: string }>} */
    this.map = new Map();
    this.kind = 'memory';
  }

  _purgeExpired(now = Date.now()) {
    const today = utcDayStamp(now);
    for (const [key, entry] of this.map) {
      if (entry.day !== today) this.map.delete(key);
    }
  }

  async get(key, now = Date.now()) {
    this._purgeExpired(now);
    const entry = this.map.get(key);
    return entry ? entry.value : 0;
  }

  async set(key, value, now = Date.now()) {
    this._purgeExpired(now);
    this.map.set(key, { value: Number(value) || 0, day: utcDayStamp(now) });
    return this.map.get(key).value;
  }

  async increment(key, now = Date.now()) {
    this._purgeExpired(now);
    const current = this.map.get(key);
    const next = (current ? current.value : 0) + 1;
    this.map.set(key, { value: next, day: utcDayStamp(now) });
    return next;
  }

  async decrement(key, now = Date.now()) {
    this._purgeExpired(now);
    const current = this.map.get(key);
    const next = Math.max(0, (current ? current.value : 0) - 1);
    if (next === 0) this.map.delete(key);
    else this.map.set(key, { value: next, day: utcDayStamp(now) });
    return next;
  }

  async delete(key) {
    this.map.delete(key);
  }

  async clear() {
    this.map.clear();
  }
}

function createMemoryQuotaStore() {
  return new MemoryQuotaStore();
}

module.exports = {
  MemoryQuotaStore,
  createMemoryQuotaStore,
  utcDayStamp,
  nextUtcMidnightMs,
  nextUtcMidnightIso,
  secondsUntilUtcMidnight,
  dayKey,
  DAY_MS,
};
