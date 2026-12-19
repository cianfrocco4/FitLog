/**
 * HS256 session JWTs and install/subscriber hashing for App Attest.
 * Uses node:crypto only.
 */

const crypto = require('crypto');

const JWT_TTL_SEC = 15 * 60;
const JWT_VERSION = 1;

function getOptionalEnv(name) {
  const v = process.env[name];
  return (v && String(v).trim()) ? String(v).trim() : null;
}

function hmacSha256(secret, value) {
  return crypto.createHmac('sha256', String(secret)).update(String(value)).digest('hex');
}

function installHashFromKeyId(keyId, salt = getOptionalEnv('INSTALL_HASH_SALT')) {
  if (!salt) throw new Error('Missing env: INSTALL_HASH_SALT');
  return hmacSha256(salt, keyId).slice(0, 16);
}

function subscriberHashFromRcUser(rcUserId, salt = getOptionalEnv('INSTALL_HASH_SALT')) {
  if (!salt) throw new Error('Missing env: INSTALL_HASH_SALT');
  return hmacSha256(salt, rcUserId).slice(0, 16);
}

function b64urlJson(obj) {
  return Buffer.from(JSON.stringify(obj)).toString('base64url');
}

function signSessionJwt(installHash, {
  secret = getOptionalEnv('ATTEST_SESSION_SECRET'),
  nowSec = Math.floor(Date.now() / 1000),
  ttlSec = JWT_TTL_SEC,
} = {}) {
  if (!secret) throw new Error('Missing env: ATTEST_SESSION_SECRET');
  const header = { alg: 'HS256', typ: 'JWT' };
  const payload = {
    sub: installHash,
    iat: nowSec,
    exp: nowSec + ttlSec,
    v: JWT_VERSION,
  };
  const h = b64urlJson(header);
  const p = b64urlJson(payload);
  const sig = crypto.createHmac('sha256', secret).update(`${h}.${p}`).digest('base64url');
  return `${h}.${p}.${sig}`;
}

function timingSafeEqualStr(a, b) {
  const left = crypto.createHash('sha256').update(String(a)).digest();
  const right = crypto.createHash('sha256').update(String(b)).digest();
  return crypto.timingSafeEqual(left, right);
}

function verifySessionJwt(token, {
  secret = getOptionalEnv('ATTEST_SESSION_SECRET'),
  nowSec = Math.floor(Date.now() / 1000),
} = {}) {
  if (!secret || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [h, p, sig] = parts;
  let header;
  let payload;
  try {
    header = JSON.parse(Buffer.from(h, 'base64url').toString('utf8'));
    payload = JSON.parse(Buffer.from(p, 'base64url').toString('utf8'));
  } catch {
    return null;
  }
  if (!header || header.alg !== 'HS256') return null;
  const expected = crypto.createHmac('sha256', secret).update(`${h}.${p}`).digest('base64url');
  if (!timingSafeEqualStr(sig, expected)) return null;
  if (!payload || payload.v !== JWT_VERSION) return null;
  if (typeof payload.sub !== 'string' || !payload.sub) return null;
  if (typeof payload.exp !== 'number' || nowSec >= payload.exp) return null;
  return payload;
}

function readBearerToken(req) {
  const raw = req.headers.authorization || req.headers.Authorization;
  if (typeof raw !== 'string') return null;
  const match = raw.match(/^Bearer\s+(\S+)/i);
  return match ? match[1] : null;
}

module.exports = {
  JWT_TTL_SEC,
  JWT_VERSION,
  hmacSha256,
  installHashFromKeyId,
  subscriberHashFromRcUser,
  signSessionJwt,
  verifySessionJwt,
  readBearerToken,
  timingSafeEqualStr,
};
