/**
 * Test-only Apple App Attest fixture builder. Generates a local X.509 chain
 * and CBOR attestation/assertion objects. Not used in production.
 */

const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { encode: cborEncode } = require('cbor-x');

const BUNDLE_ID = 'com.acianfrocco.FitLog';

function openssl(args, encoding = 'utf8') {
  return execFileSync('openssl', args, encoding ? { encoding } : undefined);
}

function uncompressedPointFromPrivateKey(keyPath) {
  const pem = fs.readFileSync(keyPath, 'utf8');
  const key = crypto.createPrivateKey(pem);
  const jwk = key.export({ format: 'jwk' });
  const x = Buffer.from(jwk.x, 'base64url');
  const y = Buffer.from(jwk.y, 'base64url');
  return Buffer.concat([Buffer.from([0x04]), x, y]);
}

function nonceExtensionDer(nonce) {
  // SEQUENCE { [1] { OCTET STRING nonce } }
  const inner = Buffer.concat([Buffer.from([0x04, 0x20]), nonce]);
  const tagged = Buffer.concat([Buffer.from([0xa1, inner.length]), inner]);
  return Buffer.concat([Buffer.from([0x30, tagged.length]), tagged]);
}

function buildAuthData({ teamId, counter, aaguid, credentialId }) {
  const rpIdHash = crypto.createHash('sha256').update(`${teamId}.${BUNDLE_ID}`).digest();
  const flags = Buffer.from([credentialId ? 0x40 : 0x00]);
  const count = Buffer.alloc(4);
  count.writeUInt32BE(counter, 0);
  if (!credentialId) {
    return Buffer.concat([rpIdHash, flags, count]);
  }
  const credLen = Buffer.alloc(2);
  credLen.writeUInt16BE(credentialId.length, 0);
  const cosePlaceholder = Buffer.from([0xa0]); // empty CBOR map
  return Buffer.concat([
    rpIdHash,
    flags,
    count,
    aaguid,
    credLen,
    credentialId,
    cosePlaceholder,
  ]);
}

function createAttestFixture({
  teamId = 'TEAMTEST12',
  challenge,
  aaguid = Buffer.from('appattest\0\0\0\0\0\0\0', 'binary'),
  counter = 0,
} = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fitlog-attest-'));
  const rootKey = path.join(dir, 'root.key');
  const rootPemPath = path.join(dir, 'root.pem');
  const intKey = path.join(dir, 'int.key');
  const intCsr = path.join(dir, 'int.csr');
  const intPemPath = path.join(dir, 'int.pem');
  const intCnf = path.join(dir, 'int.cnf');
  const leafKey = path.join(dir, 'leaf.key');
  const leafCsr = path.join(dir, 'leaf.csr');
  const leafPemPath = path.join(dir, 'leaf.pem');
  const leafCnf = path.join(dir, 'leaf.cnf');

  openssl(['ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', rootKey]);
  openssl(['ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', intKey]);
  openssl(['ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', leafKey]);

  execFileSync('openssl', [
    'req', '-new', '-x509', '-key', rootKey, '-out', rootPemPath, '-days', '2',
    '-subj', '/CN=FitLog Test App Attest Root',
    '-addext', 'basicConstraints=critical,CA:TRUE',
    '-addext', 'keyUsage=critical,keyCertSign,cRLSign',
  ], { stdio: 'ignore' });

  openssl(['req', '-new', '-key', intKey, '-out', intCsr, '-subj', '/CN=FitLog Test App Attest CA']);
  fs.writeFileSync(intCnf, 'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\n');
  openssl([
    'x509', '-req', '-in', intCsr, '-CA', rootPemPath, '-CAkey', rootKey,
    '-CAcreateserial', '-out', intPemPath, '-days', '2',
    '-extfile', intCnf,
  ]);

  const point = uncompressedPointFromPrivateKey(leafKey);
  const keyIdBuf = crypto.createHash('sha256').update(point).digest();
  const keyId = keyIdBuf.toString('base64');
  const authData = buildAuthData({
    teamId,
    counter,
    aaguid,
    credentialId: keyIdBuf,
  });
  const challengeText = challenge || crypto.randomBytes(32).toString('base64url');
  const clientDataHash = crypto.createHash('sha256').update(challengeText, 'utf8').digest();
  const nonce = crypto.createHash('sha256').update(Buffer.concat([authData, clientDataHash])).digest();

  fs.writeFileSync(
    leafCnf,
    `basicConstraints=CA:FALSE\n1.2.840.113635.100.8.2=DER:${nonceExtensionDer(nonce).toString('hex')}\n`,
  );
  openssl(['req', '-new', '-key', leafKey, '-out', leafCsr, '-subj', `/CN=${keyIdBuf.toString('hex')}`]);
  openssl([
    'x509', '-req', '-in', leafCsr, '-CA', intPemPath, '-CAkey', intKey,
    '-CAcreateserial', '-out', leafPemPath, '-days', '2',
    '-extfile', leafCnf,
  ]);

  const leafDerBuf = openssl(['x509', '-in', leafPemPath, '-outform', 'DER'], null);
  const intDerBuf = openssl(['x509', '-in', intPemPath, '-outform', 'DER'], null);

  const attestation = Buffer.from(cborEncode({
    fmt: 'apple-appattest',
    attStmt: {
      x5c: [leafDerBuf, intDerBuf],
      receipt: Buffer.from('receipt'),
    },
    authData,
  }));

  return {
    dir,
    teamId,
    challenge: challengeText,
    keyId,
    keyIdBuf,
    leafKeyPath: leafKey,
    rootPem: fs.readFileSync(rootPemPath, 'utf8'),
    attestation,
    attestationB64: attestation.toString('base64'),
    authData,
    cleanup() {
      fs.rmSync(dir, { recursive: true, force: true });
    },
  };
}

function createAssertion(fixture, { challenge, counter }) {
  const authData = buildAuthData({
    teamId: fixture.teamId,
    counter,
    aaguid: null,
    credentialId: null,
  });
  const clientDataHash = crypto.createHash('sha256').update(challenge, 'utf8').digest();
  const signed = Buffer.concat([authData, clientDataHash]);
  const key = crypto.createPrivateKey(fs.readFileSync(fixture.leafKeyPath, 'utf8'));
  const signature = crypto.sign('sha256', signed, { key, dsaEncoding: 'der' });
  const assertion = Buffer.from(cborEncode({
    signature,
    authenticatorData: authData,
  }));
  return {
    assertion,
    assertionB64: assertion.toString('base64'),
    authData,
  };
}

module.exports = {
  createAttestFixture,
  createAssertion,
  BUNDLE_ID,
};
