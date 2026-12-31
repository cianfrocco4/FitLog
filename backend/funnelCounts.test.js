const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { afterEach, beforeEach, describe, it } = require('node:test');

const {
  FunnelCountsStore,
  configureFunnelStoreForTests,
  emitFunnelClosedDays,
  formatUtcDay,
  logFunnelCountsDaily,
  totalsKey,
} = require('./funnelCounts');

function tempStateDir(prefix) {
  return fs.mkdtempSync(path.join(os.tmpdir(), prefix));
}

function parseDailyLines(lines) {
  return lines
    .filter((line) => line.startsWith('funnel_counts_daily '))
    .map((line) => JSON.parse(line.slice('funnel_counts_daily '.length)));
}

describe('FunnelCountsStore', () => {
  let logLines;
  let origLog;

  beforeEach(() => {
    logLines = [];
    origLog = console.log;
    console.log = (...args) => {
      logLines.push(args.map(String).join(' '));
    };
  });

  afterEach(() => {
    console.log = origLog;
  });

  it('creates a missing nested FUNNEL_STATE_DIR on startup', () => {
    const root = tempStateDir('funnel-nested-');
    const nested = path.join(root, 'a', 'b', 'c');
    const store = new FunnelCountsStore({
      stateDir: nested,
      minUploads: 3,
      emitGraceDays: 0,
      now: () => new Date(Date.UTC(2026, 11, 31, 12, 0, 0)),
    });
    store.initSync();
    assert.ok(fs.existsSync(nested));
    store.mergePayloadIntoKey(totalsKey('2026-12-30', '1.6'), {
      day: '2026-12-30',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    return store.persistAtomic().then(() => {
      assert.ok(fs.existsSync(path.join(nested, 'state.json')));
    });
  });

  it('sums totals across several uploads with no per-upload logs', async () => {
    const stateDir = tempStateDir('funnel-sum-');
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: () => new Date(Date.UTC(2026, 11, 31, 0, 0, 0)),
    });

    await store.recordUpload({
      day: '2026-12-30',
      app_version: '1.6',
      counts: { paywall_shown: 2, trial_started: 1 },
    });
    await store.recordUpload({
      day: '2026-12-30',
      app_version: '1.6',
      counts: { paywall_shown: 3, purchase_started: 1 },
    });

    assert.deepEqual(store.getTotalsSnapshot()['2026-12-30|1.6'], {
      paywall_shown: 5,
      trial_started: 1,
      purchase_started: 1,
    });
    assert.equal(store.getKeyEntry('2026-12-30|1.6')?.uploads, 2);
    assert.equal(logLines.filter((line) => line.includes('funnel_counts')).length, 0);
  });

  it('preserves totals across restart and emits a closed day only once', async () => {
    const stateDir = tempStateDir('funnel-restart-');
    const closedDay = '2026-12-28';
    const nowAfterClose = () => new Date(Date.UTC(2026, 11, 29, 6, 0, 0));

    const first = new FunnelCountsStore({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: nowAfterClose,
    });
    first.initSync();
    await first.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 4 },
    });
    await first.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 2, trial_started: 1 },
    });
    await first.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { purchase_started: 1 },
    });

    const restarted = new FunnelCountsStore({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: nowAfterClose,
    });
    restarted.initSync();
    assert.deepEqual(restarted.getTotalsSnapshot()[totalsKey(closedDay, '1.6')], {
      paywall_shown: 6,
      trial_started: 1,
      purchase_started: 1,
    });
    assert.equal(restarted.getKeyEntry(totalsKey(closedDay, '1.6'))?.uploads, 3);

    logLines.length = 0;
    restarted.emitClosedDaysSync();
    const dailyFirst = parseDailyLines(logLines);
    assert.equal(dailyFirst.length, 1);
    assert.equal(dailyFirst[0].day, closedDay);
    assert.equal(dailyFirst[0].app_version, '1.6');
    assert.deepEqual(dailyFirst[0].counts, {
      paywall_shown: 6,
      trial_started: 1,
      purchase_started: 1,
    });

    logLines.length = 0;
    const secondRestart = new FunnelCountsStore({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: nowAfterClose,
    });
    secondRestart.initSync();
    secondRestart.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);
  });

  it('does not lose counts under concurrent uploads', async () => {
    const stateDir = tempStateDir('funnel-concurrent-');
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: () => new Date(Date.UTC(2026, 11, 31, 0, 0, 0)),
    });

    await Promise.all(Array.from({ length: 20 }, () => store.recordUpload({
      day: '2026-12-30',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    })));

    assert.equal(store.getKeyEntry('2026-12-30|1.6')?.uploads, 20);
    assert.deepEqual(store.getTotalsSnapshot()['2026-12-30|1.6'], { paywall_shown: 20 });
  });

  it('emits exactly one daily line per closed day|app_version on rollover', async () => {
    const stateDir = tempStateDir('funnel-rollover-');
    let nowMs = Date.UTC(2026, 11, 28, 23, 0, 0);
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 2,
      emitGraceDays: 0,
      now: () => new Date(nowMs),
    });

    await store.recordUpload({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    await store.recordUpload({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { trial_started: 1 },
    });
    await store.recordUpload({
      day: '2026-12-28',
      app_version: '1.7',
      counts: { paywall_shown: 2 },
    });
    await store.recordUpload({
      day: '2026-12-28',
      app_version: '1.7',
      counts: { trial_started: 1 },
    });

    logLines.length = 0;
    store.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);

    nowMs = Date.UTC(2026, 11, 29, 1, 0, 0);
    store.emitClosedDaysSync();
    const daily = parseDailyLines(logLines);
    assert.equal(daily.length, 2);
    assert.deepEqual(
      daily.find((row) => row.app_version === '1.6')?.counts,
      { paywall_shown: 1, trial_started: 1 },
    );
    assert.deepEqual(
      daily.find((row) => row.app_version === '1.7')?.counts,
      { paywall_shown: 2, trial_started: 1 },
    );

    logLines.length = 0;
    store.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);
  });

  it('suppresses counts when uploads are below FUNNEL_MIN_UPLOADS', async () => {
    const stateDir = tempStateDir('funnel-suppress-');
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 3,
      emitGraceDays: 0,
      now: () => new Date(Date.UTC(2026, 11, 30, 0, 0, 0)),
    });

    await store.recordUpload({
      day: '2026-12-29',
      app_version: '1.6',
      counts: { paywall_shown: 9 },
    });
    await store.recordUpload({
      day: '2026-12-29',
      app_version: '1.6',
      counts: { trial_started: 1 },
    });

    store.emitClosedDaysSync();
    const daily = parseDailyLines(logLines);
    assert.equal(daily.length, 1);
    assert.equal(daily[0].day, '2026-12-29');
    assert.equal(daily[0].app_version, '1.6');
    assert.equal(daily[0].suppressed, true);
    assert.equal(daily[0].counts, undefined);
  });

  it('does not emit for the current open UTC day', async () => {
    const stateDir = tempStateDir('funnel-open-');
    const now = new Date(Date.UTC(2026, 11, 30, 15, 0, 0));
    const today = formatUtcDay(now);
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 1,
      emitGraceDays: 0,
      now: () => now,
    });

    await store.recordUpload({
      day: today,
      app_version: '1.6',
      counts: { paywall_shown: 5 },
    });

    logLines.length = 0;
    emitFunnelClosedDays();
    assert.equal(parseDailyLines(logLines).length, 0);
  });

  it('logFunnelCountsDaily uses the expected prefix', () => {
    logLines.length = 0;
    logFunnelCountsDaily({ day: '2026-12-01', app_version: '1.6', counts: { paywall_shown: 1 } });
    assert.equal(logLines.length, 1);
    assert.match(logLines[0], /^funnel_counts_daily /);
  });

  it('merges uploads that arrive within FUNNEL_EMIT_GRACE_DAYS into one emitted line', async () => {
    const closedDay = '2026-12-28';
    let nowMs = Date.UTC(2026, 11, 29, 12, 0, 0);
    const store = configureFunnelStoreForTests({
      stateDir: tempStateDir('funnel-grace-merge-'),
      minUploads: 1,
      emitGraceDays: 3,
      now: () => new Date(nowMs),
    });

    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    nowMs = Date.UTC(2026, 11, 30, 12, 0, 0);
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 2 },
    });
    nowMs = Date.UTC(2026, 11, 31, 12, 0, 0);
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { trial_started: 1 },
    });

    store.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);

    nowMs = Date.UTC(2027, 0, 1, 1, 0, 0);
    logLines.length = 0;
    store.emitClosedDaysSync();
    const daily = parseDailyLines(logLines);
    assert.equal(daily.length, 1);
    assert.deepEqual(daily[0].counts, { paywall_shown: 3, trial_started: 1 });
  });

  it('emits unsuppressed totals for four uploads split across the grace window', async () => {
    const closedDay = '2026-12-28';
    let nowMs = Date.UTC(2026, 11, 29, 8, 0, 0);
    const stateDir = tempStateDir('funnel-grace-four-');
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 3,
      emitGraceDays: 3,
      now: () => new Date(nowMs),
    });

    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    nowMs = Date.UTC(2026, 11, 30, 10, 0, 0);
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    nowMs = Date.UTC(2026, 11, 31, 10, 0, 0);
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    });
    assert.equal(store.getKeyEntry(totalsKey(closedDay, '1.6'))?.uploads, 4);

    nowMs = Date.UTC(2027, 0, 1, 0, 0, 0);
    logLines.length = 0;
    store.emitClosedDaysSync();
    const daily = parseDailyLines(logLines);
    assert.equal(daily.length, 1);
    assert.equal(daily[0].suppressed, undefined);
    assert.deepEqual(daily[0].counts, { paywall_shown: 4 });
  });

  it('does not emit before the grace window ends, including across restart', async () => {
    const closedDay = '2026-12-28';
    let nowMs = Date.UTC(2026, 11, 29, 6, 0, 0);
    const stateDir = tempStateDir('funnel-grace-wait-');
    const first = new FunnelCountsStore({
      stateDir,
      minUploads: 1,
      emitGraceDays: 3,
      now: () => new Date(nowMs),
    });
    first.initSync();
    await first.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 2 },
    });

    nowMs = Date.UTC(2026, 11, 31, 23, 0, 0);
    logLines.length = 0;
    first.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);

    const restarted = new FunnelCountsStore({
      stateDir,
      minUploads: 1,
      emitGraceDays: 3,
      now: () => new Date(nowMs),
    });
    restarted.initSync();
    restarted.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 0);

    nowMs = Date.UTC(2027, 0, 1, 12, 0, 0);
    logLines.length = 0;
    restarted.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 1);
  });

  it('ignores late uploads after emission without per-upload logs', async () => {
    const closedDay = '2026-12-28';
    const stateDir = tempStateDir('funnel-grace-late-');
    const store = configureFunnelStoreForTests({
      stateDir,
      minUploads: 1,
      emitGraceDays: 0,
      now: () => new Date(Date.UTC(2026, 11, 29, 6, 0, 0)),
    });

    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 5 },
    });
    logLines.length = 0;
    store.emitClosedDaysSync();
    assert.equal(parseDailyLines(logLines).length, 1);

    logLines.length = 0;
    await store.recordUpload({
      day: closedDay,
      app_version: '1.6',
      counts: { paywall_shown: 100 },
    });
    assert.equal(logLines.filter((line) => line.includes('funnel')).length, 0);
    assert.deepEqual(store.getTotalsSnapshot()[totalsKey(closedDay, '1.6')], {
      paywall_shown: 5,
    });
    assert.equal(store.getKeyEntry(totalsKey(closedDay, '1.6'))?.uploads, 1);
  });
});