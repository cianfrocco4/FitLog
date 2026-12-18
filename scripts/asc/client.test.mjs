import assert from "node:assert/strict";
import { afterEach, describe, it, mock } from "node:test";

import { ascGetAll, ascRequest, AscApiError, formatAscError, resolveAscUrl } from "./client.mjs";

afterEach(() => {
  mock.restoreAll();
});

describe("formatAscError", () => {
  it("joins JSON:API error code and detail", () => {
    const text = formatAscError({
      errors: [
        { code: "ENTITY_ERROR", detail: "Version is not editable" },
        { title: "Another problem" },
      ],
    });
    assert.equal(text, "ENTITY_ERROR: Version is not editable; Another problem");
  });
});

describe("resolveAscUrl", () => {
  it("prefixes relative paths and rejects other hosts", () => {
    assert.equal(
      resolveAscUrl("/v1/apps/1"),
      "https://api.appstoreconnect.apple.com/v1/apps/1"
    );
    assert.throws(
      () => resolveAscUrl("https://example.com/v1/apps"),
      /Refusing to send the App Store Connect token/
    );
  });
});

describe("ascRequest", () => {
  it("sends a bearer token and parses JSON", async () => {
    mock.method(globalThis, "fetch", async (url, init) => {
      assert.equal(url, "https://api.appstoreconnect.apple.com/v1/reviewSubmissions");
      assert.equal(init.method, "POST");
      assert.equal(init.headers.Authorization, "Bearer test-token");
      assert.equal(JSON.parse(init.body).data.type, "reviewSubmissions");
      return new Response(JSON.stringify({ data: { id: "sub-1" } }), { status: 201 });
    });
    const body = await ascRequest("test-token", "/v1/reviewSubmissions", {
      method: "POST",
      body: { data: { type: "reviewSubmissions" } },
    });
    assert.equal(body.data.id, "sub-1");
  });

  it("returns null for 204 and throws the ASC detail on failure", async () => {
    mock.method(globalThis, "fetch", async () => new Response(null, { status: 204 }));
    assert.equal(await ascRequest("t", "/v1/appStoreVersions/v/relationships/build", { method: "PATCH" }), null);

    mock.restoreAll();
    mock.method(globalThis, "fetch", async () => new Response(
      JSON.stringify({ errors: [{ code: "FORBIDDEN_ERROR", detail: "not allowed" }] }),
      { status: 403 }
    ));
    await assert.rejects(
      () => ascRequest("t", "/v1/apps/1"),
      (err) => {
        assert.ok(err instanceof AscApiError);
        assert.equal(err.status, 403);
        assert.match(err.message, /FORBIDDEN_ERROR: not allowed/);
        return true;
      }
    );
  });
});

describe("ascGetAll", () => {
  it("follows links.next on the App Store Connect host only", async () => {
    const seen = [];
    mock.method(globalThis, "fetch", async (url) => {
      seen.push(url);
      if (seen.length === 1) {
        return new Response(JSON.stringify({
          data: [{ id: "1" }],
          included: [{ type: "preReleaseVersions", id: "pre-1" }],
          links: { next: "https://api.appstoreconnect.apple.com/v1/builds?cursor=abc" },
        }), { status: 200 });
      }
      return new Response(JSON.stringify({
        data: [{ id: "2" }],
        links: {},
      }), { status: 200 });
    });
    const all = await ascGetAll("token", "/v1/builds?limit=1", { maxPages: 5 });
    assert.deepEqual(seen, [
      "https://api.appstoreconnect.apple.com/v1/builds?limit=1",
      "https://api.appstoreconnect.apple.com/v1/builds?cursor=abc",
    ]);
    assert.deepEqual(all.data.map((item) => item.id), ["1", "2"]);
    assert.equal(all.included.length, 1);
    assert.equal(all.truncated, false);
  });
});
