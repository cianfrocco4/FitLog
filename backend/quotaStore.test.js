const assert = require('node:assert/strict');
const { describe, it } = require('node:test');
const {
  createMemoryQuotaStore,
  utcDayStamp,
  dayKey,
  secondsUntilUtcMidnight,
  nextUtcMidnightIso,
} = require('./quotaStore');

describe('quotaStore memory', () => {
  it('increments, refunds, and reports quota_store kind memory', async () => {
    const store = createMemoryQuotaStore();
    assert.equal(store.kind, 'memory');
    const key = dayKey('install:abc:coachChat');
    assert.equal(await store.get(key), 0);
    assert.equal(await store.increment(key), 1);
    assert.equal(await store.increment(key), 2);
    assert.equal(await store.decrement(key), 1);
    assert.equal(await store.get(key), 1);
  });

  it('expires keys from a previous UTC day', async () => {
    const store = createMemoryQuotaStore();
    const yesterday = Date.UTC(2026, 11, 18, 23, 0, 0);
    const today = Date.UTC(2026, 11, 19, 1, 0, 0);
    const key = 'legacy-day-key';
    await store.increment(key, yesterday);
    assert.equal(await store.get(key, yesterday), 1);
    assert.equal(await store.get(key, today), 0);
    assert.equal(utcDayStamp(today), '2026-12-19');
  });

  it('computes Retry-After seconds until the next UTC midnight', () => {
    const now = Date.UTC(2026, 11, 19, 23, 59, 0);
    assert.equal(secondsUntilUtcMidnight(now), 60);
    assert.equal(nextUtcMidnightIso(now), '2026-12-20T00:00:00.000Z');
  });
});
