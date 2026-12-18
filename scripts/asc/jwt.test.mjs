import assert from "node:assert/strict";
import crypto from "node:crypto";
import { describe, it } from "node:test";

import { makeAscToken, normalizePrivateKey } from "./jwt.mjs";

function generatePem() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync("ec", {
    namedCurve: "prime256v1",
  });
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  return { publicKey, pem: String(pem) };
}

function decodePart(part) {
  return JSON.parse(Buffer.from(part, "base64url").toString("utf8"));
}

describe("normalizePrivateKey", () => {
  it("keeps a PEM that already has real newlines", () => {
    const { pem } = generatePem();
    assert.equal(normalizePrivateKey(`\n${pem}\n`), pem.trim());
  });

  it("turns a one-line GitHub secret with literal backslash-n into PEM", () => {
    const { pem } = generatePem();
    const oneLine = pem.trim().replace(/\n/g, "\\n");
    assert.equal(oneLine.includes("\n"), false);
    assert.equal(normalizePrivateKey(oneLine), pem.trim());
  });

  it("wraps a bare key body", () => {
    const wrapped = normalizePrivateKey("abcDEF123");
    assert.match(wrapped, /^-----BEGIN PRIVATE KEY-----\nabcDEF123\n-----END PRIVATE KEY-----$/);
  });

  it("does not wrap a key that already has a PKCS#8 header", () => {
    const pem = "-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----";
    assert.equal(normalizePrivateKey(pem), pem);
  });
});

describe("makeAscToken", () => {
  it("signs an ES256 App Store Connect JWT", () => {
    const { publicKey, pem } = generatePem();
    const now = 1_700_000_000;
    const token = makeAscToken({
      issuerId: "issuer-1",
      keyId: "KEY123",
      privateKeyPem: pem,
      now,
    });
    const [headerPart, payloadPart, signaturePart] = token.split(".");
    assert.equal(token.split(".").length, 3);
    assert.deepEqual(decodePart(headerPart), {
      alg: "ES256",
      kid: "KEY123",
      typ: "JWT",
    });
    assert.deepEqual(decodePart(payloadPart), {
      iss: "issuer-1",
      iat: now,
      exp: now + 19 * 60,
      aud: "appstoreconnect-v1",
    });
    const verified = crypto.verify(
      "sha256",
      Buffer.from(`${headerPart}.${payloadPart}`),
      { key: publicKey, dsaEncoding: "ieee-p1363" },
      Buffer.from(signaturePart, "base64url")
    );
    assert.equal(verified, true);
  });

  it("accepts the same key stored with literal newlines", () => {
    const { publicKey, pem } = generatePem();
    const token = makeAscToken({
      issuerId: "issuer-1",
      keyId: "KEY123",
      privateKeyPem: pem.trim().replace(/\n/g, "\\n"),
      now: 1_700_000_000,
    });
    const [headerPart, payloadPart, signaturePart] = token.split(".");
    const verified = crypto.verify(
      "sha256",
      Buffer.from(`${headerPart}.${payloadPart}`),
      { key: publicKey, dsaEncoding: "ieee-p1363" },
      Buffer.from(signaturePart, "base64url")
    );
    assert.equal(verified, true);
  });
});
