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

const { createServer } = require('./server');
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
    const previous = process.env.ATTEST_MAX_CHALLENGES;
    process.env.ATTEST_MAX_CHALLENGES = '2';
    try {
      assert.equal((await post('/v1/attest/challenge', { purpose: 'attest' })).status, 200);
      assert.equal((await post('/v1/attest/challenge', { purpose: 'assert' })).status, 200);
      const capped = await post('/v1/attest/challenge', { purpose: 'attest' });
      assert.equal(capped.status, 429);
      assert.equal(attest.outstandingChallengeCount(), 2);
    } finally {
      if (previous == null) delete process.env.ATTEST_MAX_CHALLENGES;
      else process.env.ATTEST_MAX_CHALLENGES = previous;
      attest.resetAttestState();
      attest.setRootCertPem(fixture.rootPem);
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
