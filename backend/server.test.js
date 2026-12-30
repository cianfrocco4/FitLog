const assert = require('node:assert/strict');
const http = require('node:http');
const { after, before, describe, it } = require('node:test');

process.env.CHAT_RATE_LIMIT_PER_MIN = '10000';
process.env.CHAT_RATE_LIMIT_PER_DAY = '10000';
process.env.OPENAI_API_KEY = 'sk-test-not-a-real-key';
process.env.FITLOG_PROXY_SHARED_SECRET = 'test-proxy-secret';
delete process.env.OPENAI_MODEL;
delete process.env.MAX_CHAT_MESSAGES;
delete process.env.REQUIRE_PROXY_SECRET;

const {
  createServer,
  buildChatPayload,
  validateChatBody,
  getModel,
  DEFAULT_MODEL,
  DEFAULT_MAX_CHAT_MESSAGES,
  quotaStore,
  resetRateBuckets,
  getFunnelCountTotals,
  resetFunnelCountTotals,
  logFunnelCountsReset,
} = require('./server');
const { signSessionJwt } = require('./session');

const realFetch = global.fetch;
const SECRET = 'test-proxy-secret';

function chatMessages(count) {
  return Array.from({ length: count }, (_, i) => ({
    role: i === 0 ? 'system' : (i % 2 === 1 ? 'user' : 'assistant'),
    content: i === 0 ? 'You are Workout Log AI Coach. Reply as JSON when asked.' : `turn-${i}`,
  }));
}

function withModel(value, fn) {
  const previous = process.env.OPENAI_MODEL;
  if (value == null) delete process.env.OPENAI_MODEL;
  else process.env.OPENAI_MODEL = value;
  try {
    return fn();
  } finally {
    if (previous == null) delete process.env.OPENAI_MODEL;
    else process.env.OPENAI_MODEL = previous;
  }
}

describe('default model', () => {
  it('uses gpt-6-luna when OPENAI_MODEL is unset', () => {
    withModel(null, () => {
      assert.equal(DEFAULT_MODEL, 'gpt-6-luna');
      assert.equal(getModel(), 'gpt-6-luna');
      const { payload } = buildChatPayload({
        model: 'gpt-4o-mini',
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 32,
      });
      assert.equal(payload.model, 'gpt-6-luna');
      assert.equal(payload.max_completion_tokens, 32);
      assert.equal(payload.reasoning_effort, 'none');
      assert.equal(payload.max_tokens, undefined);
    });
  });

  it('treats a blank OPENAI_MODEL as unset', () => {
    withModel('   ', () => {
      assert.equal(getModel(), 'gpt-6-luna');
    });
  });

  it('lets OPENAI_MODEL override the default without luna-only fields', () => {
    withModel('  gpt-5-mini  ', () => {
      assert.equal(getModel(), 'gpt-5-mini');
      const { payload } = buildChatPayload({
        model: 'gpt-6-luna',
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 1400,
        temperature: 0.28,
        response_format: { type: 'json_object' },
        stream: true,
      });
      assert.deepEqual(payload, {
        model: 'gpt-5-mini',
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 1400,
        temperature: 0.28,
        response_format: { type: 'json_object' },
        stream: true,
        stream_options: { include_usage: true },
      });
    });
  });

  it('keeps luna completion params for a dated gpt-6-luna snapshot override', () => {
    withModel('gpt-6-luna-2026-09-22', () => {
      const { payload } = buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 10,
      });
      assert.equal(payload.model, 'gpt-6-luna-2026-09-22');
      assert.equal(payload.max_completion_tokens, 10);
      assert.equal(payload.reasoning_effort, 'none');
    });
  });
});

describe('chat field sanitizing', () => {
  it('forwards JSON program generation temperature and response_format', () => {
    withModel(null, () => {
      const messages = [
        { role: 'system', content: 'Return a JSON object with workouts.' },
        { role: 'user', content: 'Build a 3-day split as JSON.' },
      ];
      const { payload, stream } = buildChatPayload({
        model: 'gpt-4o-mini',
        messages,
        max_tokens: 2048,
        temperature: 0.28,
        response_format: { type: 'json_object', extra: 'drop-me' },
        top_p: 0.9,
        frequency_penalty: 0.5,
      });
      assert.equal(stream, false);
      assert.deepEqual(payload, {
        model: 'gpt-6-luna',
        messages,
        max_completion_tokens: 2048,
        reasoning_effort: 'none',
        temperature: 0.28,
        response_format: { type: 'json_object' },
      });
    });
  });

  it('clamps temperature into 0..2 and drops non-finite values', () => {
    withModel(null, () => {
      assert.equal(buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        temperature: 3,
      }).payload.temperature, 2);
      assert.equal(buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        temperature: -1,
      }).payload.temperature, 0);
      assert.equal(buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        temperature: Number.NaN,
      }).payload.temperature, undefined);
      assert.equal(buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        temperature: '0.28',
      }).payload.temperature, undefined);
    });
  });

  it('forwards only boolean stream:true and json_object response_format', () => {
    withModel(null, () => {
      const dropped = buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        stream: 'true',
        response_format: { type: 'json_schema', json_schema: { name: 'x' } },
      }).payload;
      assert.equal(dropped.stream, undefined);
      assert.equal(dropped.response_format, undefined);

      const kept = buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        stream: true,
        response_format: { type: 'json_object' },
        max_tokens: 1400,
      }).payload;
      assert.equal(kept.stream, true);
      assert.deepEqual(kept.stream_options, { include_usage: true });
      assert.deepEqual(kept.response_format, { type: 'json_object' });
    });
  });

  it('caps the completion budget at MAX_CHAT_TOKENS', () => {
    withModel(null, () => {
      const { payload } = buildChatPayload({
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 99999,
      });
      assert.equal(payload.max_completion_tokens, 2048);
    });
  });
});

describe('message count', () => {
  it('accepts 28 messages and rejects 29', () => {
    assert.equal(DEFAULT_MAX_CHAT_MESSAGES, 28);
    const allowed = validateChatBody({ messages: chatMessages(28) });
    assert.equal(allowed.ok, true);
    const rejected = validateChatBody({ messages: chatMessages(29) });
    assert.equal(rejected.ok, false);
    assert.match(rejected.error, /1–28/);
    assert.equal(validateChatBody({ messages: [] }).ok, false);
  });
});

describe('HTTP chat contract', () => {
  /** @type {import('http').Server} */
  let server;
  let port;
  /** @type {Array<object>} */
  const openaiCalls = [];
  let upstreamHandler = async () => new Response('{}', {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });

  before(async () => {
    global.fetch = async (url, opts) => {
      const href = typeof url === 'string' ? url : String(url);
      if (href.startsWith('https://api.openai.com/')) {
        const body = JSON.parse(opts.body);
        openaiCalls.push(body);
        return upstreamHandler(body, opts);
      }
      return realFetch(url, opts);
    };
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    global.fetch = realFetch;
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  async function postChat(body) {
    const res = await realFetch(`http://127.0.0.1:${port}/v1/chat/completions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-FitLog-Proxy-Secret': SECRET,
      },
      body: JSON.stringify(body),
    });
    const text = await res.text();
    return {
      status: res.status,
      text,
      contentType: res.headers.get('content-type') || '',
    };
  }

  it('forwards a JSON program request and returns the JSON completion', async () => {
    delete process.env.OPENAI_MODEL;
    const completion = '{"choices":[{"message":{"content":"{\\"workouts\\":[]}"}}]}';
    upstreamHandler = async () => new Response(completion, {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const before = openaiCalls.length;
    const messages = [
      { role: 'system', content: 'Return a JSON object with workouts.' },
      { role: 'user', content: 'Build a 3-day split as JSON.' },
    ];
    const res = await postChat({
      model: 'gpt-4o-mini',
      messages,
      max_tokens: 2048,
      temperature: 0.28,
      response_format: { type: 'json_object' },
    });
    assert.equal(res.status, 200);
    assert.match(res.contentType, /application\/json/);
    assert.equal(res.text, completion);
    assert.equal(openaiCalls.length, before + 1);
    assert.deepEqual(openaiCalls.at(-1), {
      model: 'gpt-6-luna',
      messages,
      max_completion_tokens: 2048,
      reasoning_effort: 'none',
      temperature: 0.28,
      response_format: { type: 'json_object' },
    });
  });

  it('passes Coach stream:true through as SSE in one upstream call', async () => {
    delete process.env.OPENAI_MODEL;
    const sse = 'data: {"choices":[{"delta":{"content":"Hello"}}]}\n\ndata: [DONE]\n\n';
    upstreamHandler = async () => new Response(sse, {
      status: 200,
      headers: { 'Content-Type': 'text/event-stream' },
    });
    const before = openaiCalls.length;
    const messages = chatMessages(2);
    const res = await postChat({
      model: 'gpt-4o-mini',
      messages,
      max_tokens: 1400,
      stream: true,
    });
    assert.equal(res.status, 200);
    assert.match(res.contentType, /text\/event-stream/);
    assert.equal(res.text, sse);
    assert.equal(openaiCalls.length, before + 1);
    assert.deepEqual(openaiCalls.at(-1), {
      model: 'gpt-6-luna',
      messages,
      max_completion_tokens: 1400,
      reasoning_effort: 'none',
      stream: true,
      stream_options: { include_usage: true },
    });
  });

  it('forwards stream, temperature, and response_format together', async () => {
    delete process.env.OPENAI_MODEL;
    upstreamHandler = async () => new Response('data: [DONE]\n\n', {
      status: 200,
      headers: { 'Content-Type': 'text/event-stream' },
    });
    const messages = [{ role: 'user', content: 'Return JSON.' }];
    await postChat({
      messages,
      max_tokens: 500,
      stream: true,
      temperature: 0.28,
      response_format: { type: 'json_object' },
    });
    assert.deepEqual(openaiCalls.at(-1), {
      model: 'gpt-6-luna',
      messages,
      max_completion_tokens: 500,
      reasoning_effort: 'none',
      temperature: 0.28,
      response_format: { type: 'json_object' },
      stream: true,
      stream_options: { include_usage: true },
    });
  });

  it('accepts 28 messages and rejects 29 before calling OpenAI', async () => {
    delete process.env.OPENAI_MODEL;
    upstreamHandler = async () => new Response('{"ok":true}', {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const before = openaiCalls.length;
    const ok = await postChat({
      messages: chatMessages(28),
      max_tokens: 16,
    });
    assert.equal(ok.status, 200);
    assert.equal(openaiCalls.length, before + 1);
    assert.equal(openaiCalls.at(-1).messages.length, 28);

    const bad = await postChat({
      messages: chatMessages(29),
      max_tokens: 16,
    });
    assert.equal(bad.status, 400);
    assert.match(bad.text, /1–28/);
    assert.equal(openaiCalls.length, before + 1);
  });

  it('cancels the OpenAI stream when the client disconnects', async () => {
    delete process.env.OPENAI_MODEL;
    let cancelled = false;
    let upstreamSignal;
    const chunk = new TextEncoder().encode(`data: ${'x'.repeat(64 * 1024)}\n\n`);
    upstreamHandler = async (_body, opts) => {
      upstreamSignal = opts.signal;
      return new Response(new ReadableStream({
        pull(controller) {
          if (cancelled) return;
          controller.enqueue(chunk);
        },
        cancel() {
          cancelled = true;
        },
      }), {
        status: 200,
        headers: { 'Content-Type': 'text/event-stream' },
      });
    };

    await new Promise((resolve, reject) => {
      const req = http.request({
        host: '127.0.0.1',
        port,
        method: 'POST',
        path: '/v1/chat/completions',
        headers: {
          'Content-Type': 'application/json',
          'X-FitLog-Proxy-Secret': SECRET,
        },
      }, (res) => {
        res.pause();
        setTimeout(() => {
          req.destroy();
          resolve();
        }, 50);
      });
      req.on('error', () => {});
      req.end(JSON.stringify({
        messages: [{ role: 'user', content: 'hi' }],
        max_tokens: 16,
        stream: true,
      }));
      req.setTimeout(3000, () => {
        req.destroy();
        reject(new Error('client request timed out before the proxy started streaming'));
      });
    });

    const deadline = Date.now() + 2000;
    while ((!cancelled || !upstreamSignal?.aborted) && Date.now() < deadline) {
      await new Promise((resolve) => setTimeout(resolve, 20));
    }
    assert.equal(cancelled, true);
    assert.equal(upstreamSignal?.aborted, true);
  });

  it('uses OPENAI_MODEL on the wire when it is set', async () => {
    process.env.OPENAI_MODEL = 'gpt-5-mini';
    try {
      upstreamHandler = async () => new Response('{"choices":[]}', {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
      const messages = [{ role: 'user', content: 'coach reply' }];
      await postChat({
        messages,
        max_tokens: 1400,
        temperature: 0.2,
      });
      assert.deepEqual(openaiCalls.at(-1), {
        model: 'gpt-5-mini',
        messages,
        max_tokens: 1400,
        temperature: 0.2,
      });
    } finally {
      delete process.env.OPENAI_MODEL;
    }
  });
});

describe('D1 telemetry, roles, and CORS', () => {
  /** @type {import('http').Server} */
  let server;
  let port;
  const logs = [];
  let origLog;
  let upstreamHandler = async () => new Response('{}', {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });

  before(async () => {
    origLog = console.log;
    console.log = (...args) => {
      logs.push(args.map(String).join(' '));
    };
    global.fetch = async (url, opts) => {
      const href = typeof url === 'string' ? url : String(url);
      if (href.startsWith('https://api.openai.com/')) {
        return upstreamHandler(JSON.parse(opts.body), opts);
      }
      return realFetch(url, opts);
    };
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    console.log = origLog;
    global.fetch = realFetch;
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  function usageLogs() {
    return logs
      .map((line) => {
        try { return JSON.parse(line); } catch { return null; }
      })
      .filter((row) => row && (row.evt === 'ai_usage' || row.evt === 'ai_reject'));
  }

  async function postChat(body, extraHeaders = {}) {
    const res = await realFetch(`http://127.0.0.1:${port}/v1/chat/completions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-FitLog-Proxy-Secret': SECRET,
        ...extraHeaders,
      },
      body: JSON.stringify(body),
    });
    return { status: res.status, text: await res.text(), headers: res.headers };
  }

  it('parses non-stream usage and never logs prompt or response text', async () => {
    logs.length = 0;
    const prompt = 'SECRET_PROMPT_TEXT_SHOULD_NOT_APPEAR';
    const completion = 'SECRET_RESPONSE_TEXT_SHOULD_NOT_APPEAR';
    upstreamHandler = async () => new Response(JSON.stringify({
      choices: [{ message: { content: completion } }],
      usage: {
        prompt_tokens: 11,
        completion_tokens: 7,
        prompt_tokens_details: { cached_tokens: 3, cache_write_tokens: 1 },
        completion_tokens_details: { reasoning_tokens: 2 },
      },
    }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const res = await postChat({
      messages: [{ role: 'user', content: prompt }],
      max_tokens: 16,
    }, {
      'X-FitLog-AI-Kind': 'programGeneration',
      'X-FitLog-Client-Version': '1.1.0',
    });
    assert.equal(res.status, 200);
    const usage = usageLogs().find((row) => row.evt === 'ai_usage');
    assert.ok(usage);
    assert.equal(usage.kind, 'programGeneration');
    assert.equal(usage.stream, false);
    assert.equal(usage.prompt_tokens, 11);
    assert.equal(usage.cached_tokens, 3);
    assert.equal(usage.cache_write_tokens, 1);
    assert.equal(usage.completion_tokens, 7);
    assert.equal(usage.reasoning_tokens, 2);
    assert.equal(usage.quota_store, 'memory');
    assert.equal(usage.client_ver, '1.1.0');
    assert.equal(usage.auth, 'legacy');
    const joined = logs.join('\n');
    assert.equal(joined.includes(prompt), false);
    assert.equal(joined.includes(completion), false);
    assert.equal(joined.includes('approxTokens'), false);
    assert.equal(joined.includes('tokens≈'), false);
  });

  it('tees SSE usage from the final chunk without changing the client stream', async () => {
    logs.length = 0;
    const sse = [
      'data: {"choices":[{"delta":{"content":"Hello"}}]}',
      '',
      'data: {"choices":[],"usage":{"prompt_tokens":21,"completion_tokens":4,"prompt_tokens_details":{"cached_tokens":8},"completion_tokens_details":{"reasoning_tokens":0}}}',
      '',
      'data: [DONE]',
      '',
      '',
    ].join('\n');
    upstreamHandler = async () => new Response(sse, {
      status: 200,
      headers: { 'Content-Type': 'text/event-stream' },
    });
    const res = await postChat({
      messages: [{ role: 'user', content: 'stream please' }],
      max_tokens: 16,
      stream: true,
    }, { 'X-FitLog-AI-Kind': 'coachChat' });
    assert.equal(res.status, 200);
    assert.equal(res.text, sse);
    const usage = usageLogs().find((row) => row.evt === 'ai_usage');
    assert.ok(usage);
    assert.equal(usage.stream, true);
    assert.equal(usage.kind, 'coachChat');
    assert.equal(usage.prompt_tokens, 21);
    assert.equal(usage.cached_tokens, 8);
    assert.equal(usage.completion_tokens, 4);
    assert.equal(logs.join('\n').includes('Hello'), false);
    assert.equal(logs.join('\n').includes('stream please'), false);
  });

  it('accepts 27 messages, rejects 29, and rejects an invalid role', async () => {
    upstreamHandler = async () => new Response('{"ok":true}', {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const ok = await postChat({ messages: chatMessages(27), max_tokens: 8 });
    assert.equal(ok.status, 200);
    const tooMany = await postChat({ messages: chatMessages(29), max_tokens: 8 });
    assert.equal(tooMany.status, 400);
    const badRole = await postChat({
      messages: [{ role: 'tool', content: 'nope' }],
      max_tokens: 8,
    });
    assert.equal(badRole.status, 400);
    assert.match(badRole.text, /role/i);
  });

  it('lists the new CORS allow-headers', async () => {
    const res = await realFetch(`http://127.0.0.1:${port}/v1/chat/completions`, {
      method: 'OPTIONS',
    });
    assert.equal(res.status, 204);
    const allow = res.headers.get('access-control-allow-headers') || '';
    for (const name of [
      'Authorization',
      'X-FitLog-AI-Kind',
      'X-FitLog-Client-Version',
      'X-FitLog-RC-User',
      'X-FitLog-Debug-Attest',
    ]) {
      assert.match(allow, new RegExp(name, 'i'));
    }
  });
});

describe('D2 attest modes, bypass, and quotas', () => {
  /** @type {import('http').Server} */
  let server;
  let port;
  let upstreamStatus = 200;

  before(async () => {
    process.env.ATTEST_SESSION_SECRET = 'test-attest-session-secret';
    process.env.INSTALL_HASH_SALT = 'test-install-hash-salt';
    process.env.QUOTA_COACH_PER_DAY = '2';
    process.env.QUOTA_PROGRAM_PER_DAY = '2';
    process.env.QUOTA_OTHER_PER_DAY = '2';
    process.env.QUOTA_INSTALL_CHAT_PER_DAY = '3';
    global.fetch = async (url, opts) => {
      const href = typeof url === 'string' ? url : String(url);
      if (href.startsWith('https://api.openai.com/')) {
        return new Response(JSON.stringify({
          choices: [{ message: { content: 'ok' } }],
          usage: { prompt_tokens: 1, completion_tokens: 1 },
        }), {
          status: upstreamStatus,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      return realFetch(url, opts);
    };
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    delete process.env.ATTEST_MODE;
    delete process.env.LEGACY_CHAT_UNTIL;
    delete process.env.ALLOW_DEV_ATTEST_BYPASS;
    delete process.env.DEV_ATTEST_BYPASS_TOKEN;
    delete process.env.QUOTA_COACH_PER_DAY;
    delete process.env.QUOTA_PROGRAM_PER_DAY;
    delete process.env.QUOTA_OTHER_PER_DAY;
    delete process.env.QUOTA_INSTALL_CHAT_PER_DAY;
    global.fetch = realFetch;
    await quotaStore.clear();
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  async function postChat(extraHeaders = {}) {
    const res = await realFetch(`http://127.0.0.1:${port}/v1/chat/completions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-FitLog-Proxy-Secret': SECRET,
        'X-FitLog-AI-Kind': 'coachChat',
        ...extraHeaders,
      },
      body: JSON.stringify({
        messages: [{ role: 'user', content: 'quota ping' }],
        max_tokens: 8,
      }),
    });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { json = null; }
    return { status: res.status, text, json, headers: res.headers };
  }

  it('allows unattested chat when ATTEST_MODE is off or report', async () => {
    process.env.ATTEST_MODE = 'off';
    const off = await postChat();
    assert.equal(off.status, 200);
    process.env.ATTEST_MODE = 'report';
    const report = await postChat();
    assert.equal(report.status, 200);
  });

  it('rejects unattested chat in enforce unless LEGACY_CHAT_UNTIL is in the future', async () => {
    process.env.ATTEST_MODE = 'enforce';
    delete process.env.LEGACY_CHAT_UNTIL;
    const denied = await postChat();
    assert.equal(denied.status, 401);
    assert.equal(denied.json.error.code, 'attest_required');

    process.env.LEGACY_CHAT_UNTIL = new Date(Date.now() + 60_000).toISOString();
    const grace = await postChat();
    assert.equal(grace.status, 200);

    process.env.LEGACY_CHAT_UNTIL = new Date(Date.now() - 60_000).toISOString();
    const expired = await postChat();
    assert.equal(expired.status, 401);
  });

  it('accepts a valid session JWT as attested and enforces per-install quotas', async () => {
    process.env.ATTEST_MODE = 'enforce';
    delete process.env.LEGACY_CHAT_UNTIL;
    await quotaStore.clear();
    const token = signSessionJwt('installhash00001');
    const headers = { Authorization: `Bearer ${token}` };
    assert.equal((await postChat(headers)).status, 200);
    assert.equal((await postChat(headers)).status, 200);
    const limited = await postChat(headers);
    assert.equal(limited.status, 429);
    assert.equal(limited.json.error.code, 'quota_exceeded');
    assert.equal(limited.json.error.kind, 'coachChat');
    assert.equal(typeof limited.json.error.resetAt, 'string');
    assert.ok(Number(limited.headers.get('retry-after')) > 0);
  });

  it('enforces the stricter per-subscriber bucket when X-FitLog-RC-User is present', async () => {
    process.env.ATTEST_MODE = 'enforce';
    await quotaStore.clear();
    const tokenA = signSessionJwt('installhash0000a');
    const tokenB = signSessionJwt('installhash0000b');
    const rc = { 'X-FitLog-RC-User': 'rc-user-shared' };
    assert.equal((await postChat({ Authorization: `Bearer ${tokenA}`, ...rc })).status, 200);
    assert.equal((await postChat({ Authorization: `Bearer ${tokenB}`, ...rc })).status, 200);
    const limited = await postChat({ Authorization: `Bearer ${tokenA}`, ...rc });
    assert.equal(limited.status, 429);
    assert.equal(limited.json.error.code, 'quota_exceeded');
  });

  it('does not refund attested quota when the client aborts the request', async () => {
    process.env.ATTEST_MODE = 'enforce';
    process.env.QUOTA_COACH_PER_DAY = '1';
    await quotaStore.clear();
    const token = signSessionJwt('installhashabort1');
    const previousFetch = global.fetch;
    global.fetch = async (url, opts) => {
      const href = typeof url === 'string' ? url : String(url);
      if (href.startsWith('https://api.openai.com/')) {
        return new Response(new ReadableStream({
          start(controller) {
            controller.enqueue(new TextEncoder().encode('data: {"choices":[{"delta":{"content":"Hi"}}]}\n\n'));
          },
        }), {
          status: 200,
          headers: { 'Content-Type': 'text/event-stream' },
        });
      }
      return realFetch(url, opts);
    };
    try {
      await new Promise((resolve, reject) => {
        const req = http.request({
          host: '127.0.0.1',
          port,
          method: 'POST',
          path: '/v1/chat/completions',
          headers: {
            'Content-Type': 'application/json',
            'X-FitLog-Proxy-Secret': SECRET,
            'X-FitLog-AI-Kind': 'coachChat',
            Authorization: `Bearer ${token}`,
          },
        }, (res) => {
          res.pause();
          setTimeout(() => {
            req.destroy();
            resolve();
          }, 40);
        });
        req.on('error', () => {});
        req.end(JSON.stringify({
          messages: [{ role: 'user', content: 'abort me' }],
          max_tokens: 8,
          stream: true,
        }));
        req.setTimeout(3000, () => {
          req.destroy();
          reject(new Error('abort test timed out'));
        });
      });
      await new Promise((resolve) => setTimeout(resolve, 50));
      global.fetch = async (url, opts) => {
        const href = typeof url === 'string' ? url : String(url);
        if (href.startsWith('https://api.openai.com/')) {
          return new Response(JSON.stringify({
            choices: [{ message: { content: 'ok' } }],
            usage: { prompt_tokens: 1, completion_tokens: 1 },
          }), {
            status: 200,
            headers: { 'Content-Type': 'application/json' },
          });
        }
        return realFetch(url, opts);
      };
      const retry = await postChat({ Authorization: `Bearer ${token}` });
      assert.equal(retry.status, 429);
      assert.equal(retry.json.error.code, 'quota_exceeded');
    } finally {
      global.fetch = previousFetch;
      process.env.QUOTA_COACH_PER_DAY = '2';
    }
  });

  it('refunds attested quota after an upstream 5xx', async () => {
    process.env.ATTEST_MODE = 'enforce';
    process.env.QUOTA_COACH_PER_DAY = '1';
    await quotaStore.clear();
    const token = signSessionJwt('installhash00005');
    const headers = { Authorization: `Bearer ${token}` };
    upstreamStatus = 500;
    const failed = await postChat(headers);
    assert.equal(failed.status, 500);
    upstreamStatus = 200;
    const retry = await postChat(headers);
    assert.equal(retry.status, 200);
    process.env.QUOTA_COACH_PER_DAY = '2';
  });

  it('rejects the debug attest bypass in NODE_ENV=production', async () => {
    process.env.ATTEST_MODE = 'enforce';
    process.env.ALLOW_DEV_ATTEST_BYPASS = '1';
    process.env.DEV_ATTEST_BYPASS_TOKEN = 'dev-bypass-token';
    const previous = process.env.NODE_ENV;
    process.env.NODE_ENV = 'production';
    try {
      const denied = await postChat({ 'X-FitLog-Debug-Attest': 'dev-bypass-token' });
      assert.equal(denied.status, 401);
    } finally {
      if (previous == null) delete process.env.NODE_ENV;
      else process.env.NODE_ENV = previous;
    }
  });

  it('accepts the debug attest bypass outside production', async () => {
    process.env.ATTEST_MODE = 'enforce';
    process.env.ALLOW_DEV_ATTEST_BYPASS = '1';
    process.env.DEV_ATTEST_BYPASS_TOKEN = 'dev-bypass-token';
    delete process.env.NODE_ENV;
    await quotaStore.clear();
    const ok = await postChat({ 'X-FitLog-Debug-Attest': 'dev-bypass-token' });
    assert.equal(ok.status, 200);
  });
});

describe('unknown paths 404 before auth', () => {
  /** @type {import('http').Server} */
  let server;
  let port;

  before(async () => {
    process.env.MUSCLEWIKI_API_KEY = 'mw-test-not-a-real-key';
    process.env.APPLE_TEAM_ID = process.env.APPLE_TEAM_ID || 'TEAMTEST12';
    process.env.ATTEST_SESSION_SECRET = process.env.ATTEST_SESSION_SECRET || 'test-attest-session-secret';
    process.env.INSTALL_HASH_SALT = process.env.INSTALL_HASH_SALT || 'test-install-hash-salt';
    global.fetch = async (url, opts) => {
      const href = typeof url === 'string' ? url : String(url);
      if (href.startsWith('https://api.openai.com/')) {
        return new Response(JSON.stringify({
          choices: [{ message: { content: 'ok' } }],
        }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (href.startsWith('https://api.musclewiki.com/')) {
        return new Response(JSON.stringify({ results: [] }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      return realFetch(url, opts);
    };
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    global.fetch = realFetch;
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  async function request(path, { method = 'GET', secret, body } = {}) {
    const headers = {};
    if (secret) headers['X-FitLog-Proxy-Secret'] = secret;
    if (body != null) headers['Content-Type'] = 'application/json';
    const res = await realFetch(`http://127.0.0.1:${port}${path}`, {
      method,
      headers,
      body: body != null ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { json = null; }
    return { status: res.status, text, json };
  }

  const unknownPaths = [
    { method: 'GET', path: '/wp-login.php' },
    { method: 'GET', path: '/.env' },
    { method: 'GET', path: '/admin' },
    { method: 'GET', path: '/v1/form-guide/unknown' },
    { method: 'POST', path: '/no-such-route' },
    { method: 'GET', path: '/v1/chat/completions' },
    { method: 'GET', path: '/v1/funnel-counts' },
  ];

  it('returns 404 for unknown paths without a secret', async () => {
    for (const probe of unknownPaths) {
      const res = await request(probe.path, { method: probe.method });
      assert.equal(res.status, 404, `${probe.method} ${probe.path}`);
      assert.deepEqual(res.json, { error: 'Not found' });
    }
  });

  it('returns 404 for unknown paths even with a valid secret', async () => {
    for (const probe of unknownPaths) {
      const res = await request(probe.path, { method: probe.method, secret: SECRET });
      assert.equal(res.status, 404, `${probe.method} ${probe.path}`);
      assert.deepEqual(res.json, { error: 'Not found' });
    }
  });

  it('keeps health reachable without a secret', async () => {
    const res = await request('/health');
    assert.equal(res.status, 200);
    assert.equal(res.json.ok, true);
    assert.equal(res.json.service, 'fitlog-proxy');
  });

  const protectedRoutes = [
    { method: 'POST', path: '/v1/chat/completions', body: { messages: [{ role: 'user', content: 'hi' }], max_tokens: 8 } },
    { method: 'POST', path: '/v1/attest/challenge', body: { purpose: 'attest' } },
    { method: 'POST', path: '/v1/attest/verify', body: { keyId: 'x', attestation: 'y', challenge: 'z' } },
    { method: 'POST', path: '/v1/attest/session', body: { keyId: 'x', assertion: 'y', challenge: 'z' } },
    { method: 'GET', path: '/v1/form-guide/search?q=squat&limit=1' },
    { method: 'GET', path: '/v1/form-guide/exercises/1' },
    { method: 'GET', path: '/v1/form-guide/stream/videos/branded/clip.mp4' },
    { method: 'POST', path: '/v1/funnel-counts', body: { day: '2026-12-28', app_version: '1.6', counts: { paywall_shown: 1 } } },
  ];

  it('returns 401 for each real protected route without a secret', async () => {
    for (const route of protectedRoutes) {
      const res = await request(route.path, { method: route.method, body: route.body });
      assert.equal(res.status, 401, `${route.method} ${route.path}`);
      assert.deepEqual(res.json, { error: 'Unauthorized' });
    }
  });

  it('lets each real route proceed past auth when the secret is valid', async () => {
    const chat = await request('/v1/chat/completions', {
      method: 'POST',
      secret: SECRET,
      body: { messages: [{ role: 'user', content: 'hi' }], max_tokens: 8 },
    });
    assert.equal(chat.status, 200);

    const challenge = await request('/v1/attest/challenge', {
      method: 'POST',
      secret: SECRET,
      body: { purpose: 'attest' },
    });
    assert.equal(challenge.status, 200);
    assert.equal(typeof challenge.json.challenge, 'string');

    const verify = await request('/v1/attest/verify', {
      method: 'POST',
      secret: SECRET,
      body: { keyId: 'x', attestation: 'y', challenge: 'z' },
    });
    assert.notEqual(verify.status, 401);
    assert.notEqual(verify.status, 404);

    const session = await request('/v1/attest/session', {
      method: 'POST',
      secret: SECRET,
      body: { keyId: 'x', assertion: 'y', challenge: 'z' },
    });
    assert.notEqual(session.status, 401);
    assert.notEqual(session.status, 404);

    const search = await request('/v1/form-guide/search?q=squat&limit=1', { secret: SECRET });
    assert.equal(search.status, 200);

    const exercise = await request('/v1/form-guide/exercises/1', { secret: SECRET });
    assert.equal(exercise.status, 200);

    const stream = await request('/v1/form-guide/stream/videos/branded/clip.mp4', { secret: SECRET });
    assert.equal(stream.status, 200);

    const funnel = await request('/v1/funnel-counts', {
      method: 'POST',
      secret: SECRET,
      body: { day: '2026-12-28', app_version: '1.6', counts: { paywall_shown: 1 } },
    });
    assert.equal(funnel.status, 200);
  });
});

describe('POST /v1/funnel-counts', () => {
  /** @type {import('http').Server} */
  let server;
  let port;

  before(async () => {
    server = createServer();
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    port = server.address().port;
  });

  after(async () => {
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  });

  async function postFunnel(body, { secret = SECRET, headers = {}, raw } = {}) {
    const reqHeaders = {
      'Content-Type': 'application/json',
      ...headers,
    };
    if (secret) reqHeaders['X-FitLog-Proxy-Secret'] = secret;
    const res = await realFetch(`http://127.0.0.1:${port}/v1/funnel-counts`, {
      method: 'POST',
      headers: reqHeaders,
      body: raw != null ? raw : JSON.stringify(body),
    });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { json = null; }
    return { status: res.status, text, json };
  }

  it('accepts an allowlisted batch and accumulates totals', async () => {
    resetFunnelCountTotals();
    resetRateBuckets();
    const first = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 2, 'paywall_products_loaded:both': 1 },
    });
    assert.equal(first.status, 200);
    assert.deepEqual(first.json, { ok: true });

    const second = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 3, purchase_started: 1 },
    });
    assert.equal(second.status, 200);
    assert.deepEqual(getFunnelCountTotals()['2026-12-28|1.6'], {
      paywall_shown: 5,
      'paywall_products_loaded:both': 1,
      purchase_started: 1,
    });
  });

  it('returns 401 without the shared secret', async () => {
    resetRateBuckets();
    const res = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
    }, { secret: null });
    assert.equal(res.status, 401);
    assert.deepEqual(res.json, { error: 'Unauthorized' });
  });

  it('returns 400 for an unknown top-level key, count key, or value', async () => {
    resetRateBuckets();
    const unknownTop = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
      user_id: 'abc',
    });
    assert.equal(unknownTop.status, 400);

    const unknownCount = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_viewed: 1 },
    });
    assert.equal(unknownCount.status, 400);

    const unknownValue = await postFunnel({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { 'paywall_products_loaded:maybe': 1 },
    });
    assert.equal(unknownValue.status, 400);
  });

  it('returns 400 for an oversize body', async () => {
    resetRateBuckets();
    const raw = JSON.stringify({
      day: '2026-12-28',
      app_version: '1.6',
      counts: { paywall_shown: 1 },
      padding: 'x'.repeat(5000),
    });
    const res = await postFunnel(null, { raw });
    assert.equal(res.status, 400);
  });

  it('rate-limits the route', async () => {
    resetRateBuckets();
    let lastStatus = 0;
    for (let i = 0; i < 31; i += 1) {
      const res = await postFunnel({
        day: '2026-12-27',
        app_version: '1.6',
        counts: { paywall_shown: 1 },
      });
      lastStatus = res.status;
      if (res.status === 429) break;
    }
    assert.equal(lastStatus, 429);
  });

  function parseFunnelTotalLines(lines) {
    return lines
      .filter((line) => line.startsWith('funnel_counts_total '))
      .map((line) => JSON.parse(line.slice('funnel_counts_total '.length)));
  }

  it('logs combined totals after each upload, never per-batch counts alone', async () => {
    resetRateBuckets();
    resetFunnelCountTotals();
    const lines = [];
    const origLog = console.log;
    console.log = (...args) => {
      lines.push(args.map(String).join(' '));
    };
    try {
      const first = await postFunnel({
        day: '2026-12-26',
        app_version: '1.6',
        counts: { trial_started: 3, paywall_shown: 2 },
      }, {
        headers: {
          'X-FitLog-RC-User': '$RCAnonymousID:should-not-log',
          'X-Forwarded-For': '203.0.113.9',
        },
      });
      assert.equal(first.status, 200);

      const second = await postFunnel({
        day: '2026-12-26',
        app_version: '1.6',
        counts: { trial_started: 1, purchase_started: 4 },
      });
      assert.equal(second.status, 200);
    } finally {
      console.log = origLog;
    }

    assert.equal(lines.filter((line) => line.startsWith('funnel_counts ')).length, 0);

    const totals = parseFunnelTotalLines(lines);
    assert.equal(totals.length, 2);
    assert.deepEqual(totals[0].counts, { trial_started: 3, paywall_shown: 2 });
    assert.deepEqual(totals[1].counts, {
      trial_started: 4,
      paywall_shown: 2,
      purchase_started: 4,
    });
    assert.notDeepEqual(totals[1].counts, { trial_started: 1, purchase_started: 4 });

    const joined = lines.join('\n');
    assert.match(joined, /"day":"2026-12-26"/);
    assert.doesNotMatch(joined, /203\.0\.113\.9/);
    assert.doesNotMatch(joined, /127\.0\.0\.1/);
    assert.doesNotMatch(joined, /RCAnonymousID/);
    assert.doesNotMatch(joined, /should-not-log/);
    assert.doesNotMatch(joined, /X-FitLog/);
    assert.doesNotMatch(joined, /ip=/i);
  });

  it('logs separate combined totals per UTC day and app_version', async () => {
    resetRateBuckets();
    resetFunnelCountTotals();
    const lines = [];
    const origLog = console.log;
    console.log = (...args) => {
      lines.push(args.map(String).join(' '));
    };
    try {
      assert.equal((await postFunnel({
        day: '2026-12-25',
        app_version: '1.6',
        counts: { paywall_shown: 1 },
      })).status, 200);
      assert.equal((await postFunnel({
        day: '2026-12-26',
        app_version: '1.6',
        counts: { paywall_shown: 5 },
      })).status, 200);
      assert.equal((await postFunnel({
        day: '2026-12-26',
        app_version: '1.7',
        counts: { paywall_shown: 2 },
      })).status, 200);
    } finally {
      console.log = origLog;
    }

    const totals = parseFunnelTotalLines(lines);
    assert.equal(totals.length, 3);
    assert.deepEqual(
      totals.find((row) => row.day === '2026-12-25' && row.app_version === '1.6')?.counts,
      { paywall_shown: 1 },
    );
    assert.deepEqual(
      totals.find((row) => row.day === '2026-12-26' && row.app_version === '1.6')?.counts,
      { paywall_shown: 5 },
    );
    assert.deepEqual(
      totals.find((row) => row.day === '2026-12-26' && row.app_version === '1.7')?.counts,
      { paywall_shown: 2 },
    );
  });

  function addCounts(into, counts) {
    for (const [key, value] of Object.entries(counts)) {
      into[key] = (into[key] || 0) + value;
    }
  }

  function recoverFunnelTotalsFromLogs(lines) {
    const recovered = {};
    let lifetimeLast = {};
    const flushLifetime = () => {
      for (const [bucket, counts] of Object.entries(lifetimeLast)) {
        recovered[bucket] = recovered[bucket] || {};
        addCounts(recovered[bucket], counts);
      }
      lifetimeLast = {};
    };
    for (const line of lines) {
      if (line === 'funnel_counts_reset') {
        flushLifetime();
        continue;
      }
      if (!line.startsWith('funnel_counts_total ')) continue;
      const row = JSON.parse(line.slice('funnel_counts_total '.length));
      lifetimeLast[`${row.day}|${row.app_version}`] = { ...row.counts };
    }
    flushLifetime();
    return recovered;
  }

  it('recovers accepted totals across a process restart from logs', async () => {
    resetRateBuckets();
    resetFunnelCountTotals();
    const lines = [];
    const origLog = console.log;
    console.log = (...args) => {
      lines.push(args.map(String).join(' '));
    };
    try {
      logFunnelCountsReset();
      assert.equal((await postFunnel({
        day: '2026-12-24',
        app_version: '1.6',
        counts: { paywall_shown: 5, trial_started: 1 },
      })).status, 200);
      assert.equal((await postFunnel({
        day: '2026-12-24',
        app_version: '1.6',
        counts: { paywall_shown: 2 },
      })).status, 200);

      resetFunnelCountTotals();
      logFunnelCountsReset();
      assert.equal((await postFunnel({
        day: '2026-12-24',
        app_version: '1.6',
        counts: { paywall_shown: 3, purchase_started: 1 },
      })).status, 200);
    } finally {
      console.log = origLog;
    }

    const totals = parseFunnelTotalLines(lines);
    assert.equal(totals.length, 3);
    assert.deepEqual(totals[2].counts, { paywall_shown: 3, purchase_started: 1 });
    assert.notDeepEqual(totals[2].counts, {
      paywall_shown: 10,
      trial_started: 1,
      purchase_started: 1,
    });

    const recovered = recoverFunnelTotalsFromLogs(lines);
    assert.deepEqual(recovered['2026-12-24|1.6'], {
      paywall_shown: 10,
      trial_started: 1,
      purchase_started: 1,
    });
  });
});

