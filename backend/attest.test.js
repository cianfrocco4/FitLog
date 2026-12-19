const assert = require('node:assert/strict');
const { after, before, describe, it } = require('node:test');

process.env.FITLOG_PROXY_SHARED_SECRET = process.env.FITLOG_PROXY_SHARED_SECRET || 'test-proxy-secret';
process.env.OPENAI_API_KEY = process.env.OPENAI_API_KEY || 'sk-test-not-a-real-key';
process.env.APPLE_TEAM_ID = 'TEAMTEST12';
process.env.ATTEST_SESSION_SECRET = 'test-attest-session-secret';
process.env.INSTALL_HASH_SALT = 'test-install-hash-salt';
process.env.ATTEST_ALLOW_DEV = '1';
process.env.CHAT_RATE_LIMIT_PER_MIN = process.env.CHAT_RATE_LIMIT_PER_MIN || '10000';
process.env.CHAT_RATE_LIMIT_PER_DAY = process.env.CHAT_RATE_LIMIT_PER_DAY || '10000';

const { createServer, resetRateBuckets } = require('./server');
const attest = require('./attest');
const { signSessionJwt, verifySessionJwt } = require('./session');
const { createAttestFixture, createAssertion } = require('./attestFixture');

const SECRET = 'test-proxy-secret';
const realFetch = global.fetch;

describe('App Attest endpoints', () => {
  /** @type {import('http').Server} */
  let server;
  let port;
  let fixture;

  before(async () => {
    fixture = createAttestFixture({ teamId: 'TEAMTEST12' });
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    attest.resetAttestState();
    fixture.cleanup();
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  async function post(path, body, extraHeaders = {}) {
    const res = await realFetch(`http://127.0.0.1:${port}${path}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-FitLog-Proxy-Secret': SECRET,
        ...extraHeaders,
      },
      body: JSON.stringify(body),
    });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { json = null; }
    return { status: res.status, text, json };
  }

  it('issues a single-use challenge and rejects an unknown purpose', async () => {
    const ok = await post('/v1/attest/challenge', { purpose: 'attest' });
    assert.equal(ok.status, 200);
    assert.equal(typeof ok.json.challenge, 'string');
    assert.equal(ok.json.expiresIn, 300);
    const bad = await post('/v1/attest/challenge', { purpose: 'other' });
    assert.equal(bad.status, 400);
  });

  it('caps outstanding challenges so the in-memory map cannot grow without bound', async () => {
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    resetRateBuckets();
    const previous = process.env.ATTEST_MAX_CHALLENGES;
    const previousPerClient = process.env.ATTEST_MAX_CHALLENGES_PER_CLIENT;
    process.env.ATTEST_MAX_CHALLENGES = '2';
    process.env.ATTEST_MAX_CHALLENGES_PER_CLIENT = '8';
    try {
      const first = await post('/v1/attest/challenge', { purpose: 'attest' });
      const second = await post('/v1/attest/challenge', { purpose: 'assert' });
      assert.equal(first.status, 200);
      assert.equal(second.status, 200);
      const capped = await post('/v1/attest/challenge', { purpose: 'attest' });
      assert.equal(capped.status, 429);
      assert.equal(attest.outstandingChallengeCount(), 2);
      assert.equal(attest.hasChallenge(first.json.challenge), true);
      assert.equal(attest.hasChallenge(second.json.challenge), true);
      attest.consumeChallenge(first.json.challenge, 'attest');
    } finally {
      if (previous == null) delete process.env.ATTEST_MAX_CHALLENGES;
      else process.env.ATTEST_MAX_CHALLENGES = previous;
      if (previousPerClient == null) delete process.env.ATTEST_MAX_CHALLENGES_PER_CLIENT;
      else process.env.ATTEST_MAX_CHALLENGES_PER_CLIENT = previousPerClient;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
      resetRateBuckets();
    }
  });

  it('keeps the attest per-minute limit when X-Forwarded-For is rotated on the same socket', async () => {
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    resetRateBuckets();
    const previousLimit = process.env.ATTEST_RATE_LIMIT_PER_MIN;
    const previousTrust = process.env.TRUST_PROXY;
    process.env.ATTEST_RATE_LIMIT_PER_MIN = '2';
    process.env.TRUST_PROXY = '0';
    try {
      const first = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.1',
      });
      const second = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.2',
      });
      const rotated = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '203.0.113.77',
      });
      assert.equal(first.status, 200);
      assert.equal(second.status, 200);
      assert.equal(rotated.status, 429);
    } finally {
      if (previousLimit == null) delete process.env.ATTEST_RATE_LIMIT_PER_MIN;
      else process.env.ATTEST_RATE_LIMIT_PER_MIN = previousLimit;
      if (previousTrust == null) delete process.env.TRUST_PROXY;
      else process.env.TRUST_PROXY = previousTrust;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
      resetRateBuckets();
    }
  });

  it('gives separate attest buckets to different rightmost forwarded clients behind one proxy peer', async () => {
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    resetRateBuckets();
    const previousLimit = process.env.ATTEST_RATE_LIMIT_PER_MIN;
    const previousTrust = process.env.TRUST_PROXY;
    process.env.ATTEST_RATE_LIMIT_PER_MIN = '1';
    process.env.TRUST_PROXY = '1';
    try {
      const clientA = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.1, 203.0.113.10',
      });
      const clientAAgain = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.1, 203.0.113.10',
      });
      const clientB = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.1, 203.0.113.11',
      });
      assert.equal(clientA.status, 200);
      assert.equal(clientAAgain.status, 429);
      assert.equal(clientB.status, 200);
    } finally {
      if (previousLimit == null) delete process.env.ATTEST_RATE_LIMIT_PER_MIN;
      else process.env.ATTEST_RATE_LIMIT_PER_MIN = previousLimit;
      if (previousTrust == null) delete process.env.TRUST_PROXY;
      else process.env.TRUST_PROXY = previousTrust;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
      resetRateBuckets();
    }
  });

  it('does not open a new attest bucket when only the leftmost X-Forwarded-For hop is rotated', async () => {
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    resetRateBuckets();
    const previousLimit = process.env.ATTEST_RATE_LIMIT_PER_MIN;
    const previousTrust = process.env.TRUST_PROXY;
    process.env.ATTEST_RATE_LIMIT_PER_MIN = '2';
    process.env.TRUST_PROXY = '1';
    try {
      const first = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.1, 203.0.113.10',
      });
      const second = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '198.51.100.99, 203.0.113.10',
      });
      const rotatedLeft = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '203.0.113.77, 203.0.113.10',
      });
      assert.equal(first.status, 200);
      assert.equal(second.status, 200);
      assert.equal(rotatedLeft.status, 429);
    } finally {
      if (previousLimit == null) delete process.env.ATTEST_RATE_LIMIT_PER_MIN;
      else process.env.ATTEST_RATE_LIMIT_PER_MIN = previousLimit;
      if (previousTrust == null) delete process.env.TRUST_PROXY;
      else process.env.TRUST_PROXY = previousTrust;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
      resetRateBuckets();
    }
  });

  it('does not let one client drain the global attest limit after exceeding its own per-minute cap', async () => {
    attest.resetAttestState();
    attest.setRootCertPem(fixture.rootPem);
    resetRateBuckets();
    const previousLimit = process.env.ATTEST_RATE_LIMIT_PER_MIN;
    const previousGlobal = process.env.ATTEST_GLOBAL_RATE_LIMIT_PER_MIN;
    const previousTrust = process.env.TRUST_PROXY;
    process.env.ATTEST_RATE_LIMIT_PER_MIN = '1';
    process.env.ATTEST_GLOBAL_RATE_LIMIT_PER_MIN = '3';
    process.env.TRUST_PROXY = '1';
    try {
      const first = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '203.0.113.10',
      });
      assert.equal(first.status, 200);
      for (let i = 0; i < 5; i += 1) {
        const hammer = await post('/v1/attest/challenge', { purpose: 'attest' }, {
          'X-Forwarded-For': '203.0.113.10',
        });
        assert.equal(hammer.status, 429);
      }
      const other = await post('/v1/attest/challenge', { purpose: 'attest' }, {
        'X-Forwarded-For': '203.0.113.11',
      });
      assert.equal(other.status, 200);
    } finally {
      if (previousLimit == null) delete process.env.ATTEST_RATE_LIMIT_PER_MIN;
      else process.env.ATTEST_RATE_LIMIT_PER_MIN = previousLimit;
      if (previousGlobal == null) delete process.env.ATTEST_GLOBAL_RATE_LIMIT_PER_MIN;
      else process.env.ATTEST_GLOBAL_RATE_LIMIT_PER_MIN = previousGlobal;
      if (previousTrust == null) delete process.env.TRUST_PROXY;
      else process.env.TRUST_PROXY = previousTrust;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
      resetRateBuckets();
    }
  });

  it('verifies a generated attestation chain and issues a session JWT', async () => {
    const challengeRes = await post('/v1/attest/challenge', { purpose: 'attest' });
    const challenge = challengeRes.json.challenge;
    const live = createAttestFixture({ teamId: 'TEAMTEST12', challenge });
    attest.setRootCertPem(live.rootPem);
    try {
      const verified = await post('/v1/attest/verify', {
        keyId: live.keyId,
        attestation: live.attestationB64,
        challenge,
      });
      assert.equal(verified.status, 200, verified.text);
      assert.equal(verified.json.ok, true);

      const replay = await post('/v1/attest/verify', {
        keyId: live.keyId,
        attestation: live.attestationB64,
        challenge,
      });
      assert.equal(replay.status, 400);
      assert.match(replay.text, /challenge/i);

      const assertChallenge = await post('/v1/attest/challenge', { purpose: 'assert' });
      const assertion = createAssertion(live, {
        challenge: assertChallenge.json.challenge,
        counter: 1,
      });
      const session = await post('/v1/attest/session', {
        keyId: live.keyId,
        assertion: assertion.assertionB64,
        challenge: assertChallenge.json.challenge,
      });
      assert.equal(session.status, 200, session.text);
      assert.equal(typeof session.json.token, 'string');
      const payload = verifySessionJwt(session.json.token);
      assert.equal(payload.v, 1);
      assert.equal(typeof payload.sub, 'string');
      assert.equal(payload.sub.length, 16);

      const replayAssertChallenge = assertChallenge.json.challenge;
      const replaySession = await post('/v1/attest/session', {
        keyId: live.keyId,
        assertion: assertion.assertionB64,
        challenge: replayAssertChallenge,
      });
      assert.equal(replaySession.status, 400);

      const nextChallenge = await post('/v1/attest/challenge', { purpose: 'assert' });
      const stale = createAssertion(live, {
        challenge: nextChallenge.json.challenge,
        counter: 1,
      });
      const regression = await post('/v1/attest/session', {
        keyId: live.keyId,
        assertion: stale.assertionB64,
        challenge: nextChallenge.json.challenge,
      });
      assert.equal(regression.status, 400);
      assert.match(regression.text, /counter/i);
    } finally {
      live.cleanup();
      attest.setRootCertPem(fixture.rootPem);
    }
  });

  it('rejects an expired session JWT', () => {
    const token = signSessionJwt('abcdabcdabcdabcd', {
      nowSec: Math.floor(Date.now() / 1000) - 16 * 60,
      ttlSec: 15 * 60,
    });
    assert.equal(verifySessionJwt(token), null);
  });
});
