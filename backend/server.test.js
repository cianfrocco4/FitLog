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
} = require('./server');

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
  it('accepts 25 messages (24 turns + system) and rejects 26', () => {
    assert.equal(DEFAULT_MAX_CHAT_MESSAGES, 25);
    const allowed = validateChatBody({ messages: chatMessages(25) });
    assert.equal(allowed.ok, true);
    const rejected = validateChatBody({ messages: chatMessages(26) });
    assert.equal(rejected.ok, false);
    assert.match(rejected.error, /1–25/);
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
    });
  });

  it('accepts 25 messages and rejects 26 before calling OpenAI', async () => {
    delete process.env.OPENAI_MODEL;
    upstreamHandler = async () => new Response('{"ok":true}', {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const before = openaiCalls.length;
    const ok = await postChat({
      messages: chatMessages(25),
      max_tokens: 16,
    });
    assert.equal(ok.status, 200);
    assert.equal(openaiCalls.length, before + 1);
    assert.equal(openaiCalls.at(-1).messages.length, 25);

    const bad = await postChat({
      messages: chatMessages(26),
      max_tokens: 16,
    });
    assert.equal(bad.status, 400);
    assert.match(bad.text, /1–25/);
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
