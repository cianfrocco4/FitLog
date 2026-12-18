/**
 * App Store Connect ES256 JWTs.
 * Shared by the review-intake and release workflows. No npm dependencies.
 */

import crypto from "node:crypto";

/**
 * GitHub Actions secrets are often a one-line PEM with literal "\n",
 * or the base64 body of the .p8 without BEGIN/END lines.
 * Apple's keys are PKCS#8 ("BEGIN PRIVATE KEY").
 */
export function normalizePrivateKey(raw) {
  let key = String(raw ?? "").trim();
  if (key.includes("\\n") && !key.includes("\n")) {
    key = key.replace(/\\n/g, "\n");
  }
  if (!key.includes("BEGIN PRIVATE KEY")) {
    key = `-----BEGIN PRIVATE KEY-----\n${key}\n-----END PRIVATE KEY-----`;
  }
  return key;
}

function base64url(input) {
  const buf = Buffer.isBuffer(input) ? input : Buffer.from(input);
  return buf.toString("base64url");
}

/** App Store Connect JWT (ES256). Apple accepts tokens up to 20 minutes. */
export function makeAscToken({
  issuerId,
  keyId,
  privateKeyPem,
  now = Math.floor(Date.now() / 1000),
}) {
  if (!issuerId || !keyId || !privateKeyPem) {
    throw new Error("makeAscToken requires issuerId, keyId, and privateKeyPem");
  }
  const header = base64url(
    JSON.stringify({ alg: "ES256", kid: keyId, typ: "JWT" })
  );
  const payload = base64url(
    JSON.stringify({
      iss: issuerId,
      iat: now,
      exp: now + 19 * 60,
      aud: "appstoreconnect-v1",
    })
  );
  const data = `${header}.${payload}`;
  const key = crypto.createPrivateKey(normalizePrivateKey(privateKeyPem));
  const signature = crypto.sign("sha256", Buffer.from(data), {
    key,
    dsaEncoding: "ieee-p1363",
  });
  return `${data}.${base64url(signature)}`;
}
