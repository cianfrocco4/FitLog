/**
 * Apple App Attest verification (attestation + assertion) and one-time challenges.
 * X.509 / ECDSA / SHA-256 use node:crypto. CBOR uses cbor-x.
 *
 * The pinned Apple App Attestation Root CA lives in apple-app-attest-root.pem
 * and can be replaced in tests via setRootCertPem().
 */

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { decode: cborDecode } = require('cbor-x');
const { installHashFromKeyId, signSessionJwt } = require('./session');

const APPLE_BUNDLE_ID = 'com.acianfrocco.FitLog';
const NONCE_OID = '1.2.840.113635.100.8.2';
const CHALLENGE_TTL_MS = 300_000;
const DEFAULT_MAX_CHALLENGES = 10_000;
const DEFAULT_MAX_CHALLENGES_PER_CLIENT = 8;
const CHALLENGE_SWEEP_MS = 60_000;
const AAGUID_PROD = Buffer.from('appattest\0\0\0\0\0\0\0', 'binary');
const AAGUID_DEV = Buffer.from('appattestdevelop', 'ascii');
const DEFAULT_ROOT_PEM_PATH = path.join(__dirname, 'apple-app-attest-root.pem');

/** @type {Map<string, { purpose: string, expiresAt: number, clientId: string }>} */
const challenges = new Map();
/** @type {Map<string, { keyId: string, publicKey: string, signCount: number, createdAt: string }>} */
const attestedKeys = new Map();

let rootCertPemOverride = null;

function getOptionalEnv(name) {
  const v = process.env[name];
  return (v && String(v).trim()) ? String(v).trim() : null;
}

function setRootCertPem(pem) {
  rootCertPemOverride = pem || null;
}

function resetAttestState() {
  challenges.clear();
  attestedKeys.clear();
  rootCertPemOverride = null;
}

function loadRootCertPem() {
  if (rootCertPemOverride) return rootCertPemOverride;
  const fromEnv = getOptionalEnv('ATTEST_ROOT_CA_PEM');
  if (fromEnv) return fromEnv.replace(/\\n/g, '\n');
  return fs.readFileSync(DEFAULT_ROOT_PEM_PATH, 'utf8');
}

function sha256(buf) {
  return crypto.createHash('sha256').update(buf).digest();
}

function decodeBase64Flexible(value) {
  if (Buffer.isBuffer(value)) return value;
  if (value instanceof Uint8Array) return Buffer.from(value);
  if (typeof value !== 'string' || !value) return null;
  const trimmed = value.trim();
  try {
    if (/^[A-Za-z0-9_-]+$/.test(trimmed) && !trimmed.includes('+') && !trimmed.includes('/')) {
      return Buffer.from(trimmed, 'base64url');
    }
    return Buffer.from(trimmed, 'base64');
  } catch {
    return null;
  }
}

function decodeChallengeBytes(challenge) {
  if (typeof challenge !== 'string' || !challenge) return null;
  // Hash the UTF-8 challenge string the server issued (base64url text).
  return Buffer.from(challenge, 'utf8');
}

function purgeExpiredChallenges(now = Date.now()) {
  for (const [key, entry] of challenges) {
    if (now >= entry.expiresAt) challenges.delete(key);
  }
}

function maxOutstandingChallenges() {
  const raw = process.env.ATTEST_MAX_CHALLENGES;
  const n = Number.parseInt(String(raw || '').trim(), 10);
  return Number.isFinite(n) && n > 0 ? n : DEFAULT_MAX_CHALLENGES;
}

function maxChallengesPerClient() {
  const raw = process.env.ATTEST_MAX_CHALLENGES_PER_CLIENT;
  const n = Number.parseInt(String(raw || '').trim(), 10);
  return Number.isFinite(n) && n > 0 ? n : DEFAULT_MAX_CHALLENGES_PER_CLIENT;
}

function outstandingForClient(clientId) {
  let count = 0;
  for (const entry of challenges.values()) {
    if (entry.clientId === clientId) count += 1;
  }
  return count;
}

function issueChallenge(purpose, clientId = 'unknown') {
  if (purpose !== 'attest' && purpose !== 'assert') {
    const err = new Error('purpose must be "attest" or "assert"');
    err.status = 400;
    throw err;
  }
  purgeExpiredChallenges();
  const owner = String(clientId || 'unknown');
  if (outstandingForClient(owner) >= maxChallengesPerClient()) {
    const err = new Error('Too many outstanding challenges for this client');
    err.status = 429;
    throw err;
  }
  if (challenges.size >= maxOutstandingChallenges()) {
    const err = new Error('Too many outstanding challenges');
    err.status = 429;
    throw err;
  }
  const challenge = crypto.randomBytes(32).toString('base64url');
  challenges.set(challenge, {
    purpose,
    expiresAt: Date.now() + CHALLENGE_TTL_MS,
    clientId: owner,
  });
  return { challenge, expiresIn: 300 };
}

function outstandingChallengeCount() {
  purgeExpiredChallenges();
  return challenges.size;
}

function hasChallenge(challenge) {
  purgeExpiredChallenges();
  return challenges.has(challenge);
}

const challengeSweep = setInterval(() => {
  purgeExpiredChallenges();
}, CHALLENGE_SWEEP_MS);
if (typeof challengeSweep.unref === 'function') challengeSweep.unref();

function consumeChallenge(challenge, expectedPurpose) {
  purgeExpiredChallenges();
  if (typeof challenge !== 'string' || !challenge) {
    const err = new Error('Missing challenge');
    err.status = 400;
    throw err;
  }
  const entry = challenges.get(challenge);
  if (!entry) {
    const err = new Error('Unknown or expired challenge');
    err.status = 400;
    throw err;
  }
  challenges.delete(challenge);
  if (Date.now() >= entry.expiresAt) {
    const err = new Error('Unknown or expired challenge');
    err.status = 400;
    throw err;
  }
  if (entry.purpose !== expectedPurpose) {
    const err = new Error('Challenge purpose mismatch');
    err.status = 400;
    throw err;
  }
  return true;
}

/** Minimal DER reader for X.509 nonce extensions. */
function readDer(buf, offset = 0) {
  if (offset >= buf.length) throw new Error('DER truncated');
  const tag = buf[offset];
  let i = offset + 1;
  if (i >= buf.length) throw new Error('DER truncated');
  let len = buf[i];
  i += 1;
  if (len & 0x80) {
    const n = len & 0x7f;
    if (n === 0 || n > 4 || i + n > buf.length) throw new Error('DER length');
    len = 0;
    for (let k = 0; k < n; k += 1) len = (len << 8) | buf[i + k];
    i += n;
  }
  if (i + len > buf.length) throw new Error('DER truncated');
  return { tag, start: offset, headerEnd: i, end: i + len, contents: buf.subarray(i, i + len) };
}

function decodeOid(contents) {
  if (!contents.length) return '';
  const parts = [Math.floor(contents[0] / 40), contents[0] % 40];
  let value = 0;
  for (let i = 1; i < contents.length; i += 1) {
    value = (value << 7) | (contents[i] & 0x7f);
    if ((contents[i] & 0x80) === 0) {
      parts.push(value);
      value = 0;
    }
  }
  return parts.join('.');
}

function findNonceOctetString(nodeBuf) {
  // Walk constructed nodes looking for OID 1.2.840.113635.100.8.2 then the
  // following extnValue OCTET STRING wrapping SEQUENCE { [1] { OCTET STRING nonce } }.
  function walk(buf, start, end) {
    let offset = start;
    while (offset < end) {
      const node = readDer(buf, offset);
      if (node.tag === 0x06) {
        const oid = decodeOid(node.contents);
        if (oid === NONCE_OID) {
          // Next sibling(s): optional BOOLEAN critical, then OCTET STRING.
          let sibOff = node.end;
          while (sibOff < end) {
            const sib = readDer(buf, sibOff);
            if (sib.tag === 0x04) {
              return extractNonceFromExtnValue(sib.contents);
            }
            sibOff = sib.end;
          }
        }
      }
      if (node.tag & 0x20) {
        const found = walk(buf, node.headerEnd, node.end);
        if (found) return found;
      }
      offset = node.end;
    }
    return null;
  }
  return walk(nodeBuf, 0, nodeBuf.length);
}

function extractNonceFromExtnValue(extnValue) {
  // Apple: DER SEQUENCE containing a single OCTET STRING (possibly nested in [1]).
  const seq = readDer(extnValue, 0);
  const search = (buf, start, end) => {
    let offset = start;
    while (offset < end) {
      const node = readDer(buf, offset);
      if (node.tag === 0x04 && node.contents.length === 32) {
        return Buffer.from(node.contents);
      }
      if (node.tag & 0x20) {
        const inner = search(buf, node.headerEnd, node.end);
        if (inner) return inner;
      }
      offset = node.end;
    }
    return null;
  };
  if (seq.tag === 0x04 && seq.contents.length === 32) return Buffer.from(seq.contents);
  return search(extnValue, seq.headerEnd, seq.end);
}

function parseAuthData(authData, { attested } = { attested: true }) {
  if (!Buffer.isBuffer(authData)) authData = Buffer.from(authData);
  if (authData.length < 37) throw Object.assign(new Error('authData too short'), { status: 400 });
  const rpIdHash = authData.subarray(0, 32);
  const flags = authData[32];
  const counter = authData.readUInt32BE(33);
  if (!attested) {
    return { rpIdHash, flags, counter, aaguid: null, credentialId: null };
  }
  if (authData.length < 55) throw Object.assign(new Error('attested authData too short'), { status: 400 });
  const aaguid = authData.subarray(37, 53);
  const credIdLen = authData.readUInt16BE(53);
  if (authData.length < 55 + credIdLen) {
    throw Object.assign(new Error('credentialId truncated'), { status: 400 });
  }
  const credentialId = authData.subarray(55, 55 + credIdLen);
  return { rpIdHash, flags, counter, aaguid, credentialId };
}

function expectedRpIdHash() {
  const teamId = getOptionalEnv('APPLE_TEAM_ID');
  if (!teamId) {
    const err = new Error('APPLE_TEAM_ID is required for App Attest');
    err.status = 503;
    throw err;
  }
  return sha256(Buffer.from(`${teamId}.${APPLE_BUNDLE_ID}`, 'utf8'));
}

function aaguidAllowed(aaguid) {
  if (aaguid.equals(AAGUID_PROD)) return true;
  if (aaguid.equals(AAGUID_DEV) && process.env.ATTEST_ALLOW_DEV === '1') return true;
  return false;
}

function publicKeyUncompressedPoint(cert) {
  const jwk = cert.publicKey.export({ format: 'jwk' });
  if (!jwk.x || !jwk.y) throw new Error('Leaf certificate is not an EC key');
  const x = Buffer.from(jwk.x, 'base64url');
  const y = Buffer.from(jwk.y, 'base64url');
  return Buffer.concat([Buffer.from([0x04]), x, y]);
}

function verifyCertChain(x5c, rootPem) {
  if (!Array.isArray(x5c) || x5c.length < 1) {
    throw Object.assign(new Error('attestation x5c missing'), { status: 400 });
  }
  const certs = x5c.map((der) => new crypto.X509Certificate(Buffer.from(der)));
  const root = new crypto.X509Certificate(rootPem);
  const now = Date.now();
  for (const cert of [...certs, root]) {
    if (now < Date.parse(cert.validFrom) || now > Date.parse(cert.validTo)) {
      throw Object.assign(new Error('certificate expired or not yet valid'), { status: 400 });
    }
  }
  for (let i = 0; i < certs.length - 1; i += 1) {
    const child = certs[i];
    const issuer = certs[i + 1];
    if (!child.checkIssued(issuer) || !child.verify(issuer.publicKey)) {
      throw Object.assign(new Error('certificate chain invalid'), { status: 400 });
    }
  }
  const last = certs[certs.length - 1];
  const anchored = (last.fingerprint256 === root.fingerprint256)
    || (last.checkIssued(root) && last.verify(root.publicKey));
  if (!anchored) {
    throw Object.assign(new Error('certificate chain does not reach pinned root'), { status: 400 });
  }
  return certs[0];
}

function keyIdBuffer(keyId) {
  const decoded = decodeBase64Flexible(keyId);
  if (!decoded || decoded.length === 0) {
    throw Object.assign(new Error('Invalid keyId'), { status: 400 });
  }
  return decoded;
}

function asBuffer(value) {
  if (Buffer.isBuffer(value)) return value;
  if (value instanceof Uint8Array) return Buffer.from(value);
  if (typeof value === 'string') {
    const decoded = decodeBase64Flexible(value);
    if (decoded) return decoded;
  }
  return null;
}

function verifyAttestation({ keyId, attestation, challenge }) {
  consumeChallenge(challenge, 'attest');
  const attestationBuf = asBuffer(attestation);
  if (!attestationBuf) throw Object.assign(new Error('Invalid attestation'), { status: 400 });

  let decoded;
  try {
    decoded = cborDecode(attestationBuf);
  } catch {
    throw Object.assign(new Error('Attestation is not valid CBOR'), { status: 400 });
  }
  if (!decoded || decoded.fmt !== 'apple-appattest' || !decoded.attStmt || !decoded.authData) {
    throw Object.assign(new Error('Unexpected attestation format'), { status: 400 });
  }

  const authData = Buffer.from(decoded.authData);
  const parsed = parseAuthData(authData, { attested: true });
  const leaf = verifyCertChain(decoded.attStmt.x5c, loadRootCertPem());

  const clientDataHash = sha256(decodeChallengeBytes(challenge));
  const nonce = sha256(Buffer.concat([authData, clientDataHash]));
  const certNonce = findNonceOctetString(leaf.raw);
  if (!certNonce || certNonce.length !== nonce.length || !crypto.timingSafeEqual(certNonce, nonce)) {
    throw Object.assign(new Error('Attestation nonce mismatch'), { status: 400 });
  }

  const rpExpected = expectedRpIdHash();
  if (parsed.rpIdHash.length !== rpExpected.length || !crypto.timingSafeEqual(parsed.rpIdHash, rpExpected)) {
    throw Object.assign(new Error('rpIdHash mismatch'), { status: 400 });
  }
  if (parsed.counter !== 0) {
    throw Object.assign(new Error('attestation counter must be 0'), { status: 400 });
  }
  if (!aaguidAllowed(parsed.aaguid)) {
    throw Object.assign(new Error('aaguid not allowed'), { status: 400 });
  }

  const keyIdBuf = keyIdBuffer(keyId);
  if (parsed.credentialId.length !== keyIdBuf.length || !crypto.timingSafeEqual(parsed.credentialId, keyIdBuf)) {
    throw Object.assign(new Error('credentialId does not match keyId'), { status: 400 });
  }

  const uncompressed = publicKeyUncompressedPoint(leaf);
  const hashedPoint = sha256(uncompressed);
  if (hashedPoint.length !== keyIdBuf.length || !crypto.timingSafeEqual(hashedPoint, keyIdBuf)) {
    throw Object.assign(new Error('keyId does not match credential public key'), { status: 400 });
  }

  const storedKeyId = Buffer.from(keyIdBuf).toString('base64');
  const record = {
    keyId: storedKeyId,
    publicKey: leaf.publicKey.export({ type: 'spki', format: 'pem' }),
    signCount: 0,
    createdAt: new Date().toISOString(),
  };
  attestedKeys.set(storedKeyId, record);
  attestedKeys.set(keyIdBuf.toString('base64url'), record);
  return { ok: true, keyId: storedKeyId };
}

function lookupAttestedKey(keyId) {
  const buf = keyIdBuffer(keyId);
  return attestedKeys.get(buf.toString('base64'))
    || attestedKeys.get(buf.toString('base64url'))
    || attestedKeys.get(String(keyId))
    || null;
}

function verifyAssertionSignature(publicKeyPem, authData, challenge, signature) {
  const clientDataHash = sha256(decodeChallengeBytes(challenge));
  const signed = Buffer.concat([authData, clientDataHash]);
  const key = crypto.createPublicKey(publicKeyPem);
  const sig = Buffer.from(signature);
  const derOk = crypto.verify('sha256', signed, { key, dsaEncoding: 'der' }, sig);
  if (derOk) return true;
  return crypto.verify('sha256', signed, { key, dsaEncoding: 'ieee-p1363' }, sig);
}

function verifySession({ keyId, assertion, challenge }) {
  consumeChallenge(challenge, 'assert');
  const stored = lookupAttestedKey(keyId);
  if (!stored) throw Object.assign(new Error('Unknown keyId'), { status: 400 });

  const assertionBuf = asBuffer(assertion);
  if (!assertionBuf) throw Object.assign(new Error('Invalid assertion'), { status: 400 });

  let decoded;
  try {
    decoded = cborDecode(assertionBuf);
  } catch {
    throw Object.assign(new Error('Assertion is not valid CBOR'), { status: 400 });
  }
  if (!decoded || !decoded.signature || !decoded.authenticatorData) {
    throw Object.assign(new Error('Unexpected assertion format'), { status: 400 });
  }

  const authData = Buffer.from(decoded.authenticatorData);
  const parsed = parseAuthData(authData, { attested: false });
  const rpExpected = expectedRpIdHash();
  if (parsed.rpIdHash.length !== rpExpected.length || !crypto.timingSafeEqual(parsed.rpIdHash, rpExpected)) {
    throw Object.assign(new Error('rpIdHash mismatch'), { status: 400 });
  }
  if (!(parsed.counter > stored.signCount)) {
    throw Object.assign(new Error('assertion counter regression'), { status: 400 });
  }
  const signature = Buffer.from(decoded.signature);
  if (!verifyAssertionSignature(stored.publicKey, authData, challenge, signature)) {
    throw Object.assign(new Error('assertion signature invalid'), { status: 400 });
  }

  stored.signCount = parsed.counter;
  const keyIdBuf = keyIdBuffer(keyId);
  const install = installHashFromKeyId(keyIdBuf.toString('base64'));
  const token = signSessionJwt(install);
  return {
    token,
    tokenType: 'Bearer',
    expiresIn: 15 * 60,
    install,
  };
}

function getAttestedKeyRecord(keyId) {
  return lookupAttestedKey(keyId);
}

module.exports = {
  APPLE_BUNDLE_ID,
  CHALLENGE_TTL_MS,
  AAGUID_PROD,
  AAGUID_DEV,
  setRootCertPem,
  resetAttestState,
  loadRootCertPem,
  issueChallenge,
  consumeChallenge,
  outstandingChallengeCount,
  hasChallenge,
  DEFAULT_MAX_CHALLENGES,
  DEFAULT_MAX_CHALLENGES_PER_CLIENT,
  verifyAttestation,
  verifySession,
  getAttestedKeyRecord,
  parseAuthData,
  findNonceOctetString,
  sha256,
};
