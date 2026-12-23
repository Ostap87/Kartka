// Kartka — generator of TestVectors/crypto-v1.json (SECURITY §4.5).
//
// PURPOSE: an implementation of the formats in docs/SECURITY.md that is
// independent of the Swift code, so that the future CWCrypto package can be
// checked against bytes it did not produce itself. It uses only Node.js
// built-in `crypto` (OpenSSL). It is a TEST TOOL: it is not product code, it
// never handles real keys, and every key and nonce below is a fixed,
// public, worthless test value.
//
// Run:  node TestVectors/generate-crypto-v1.js
// The output is deterministic: the same script always writes the same file.
//
// Authorized by the owner on 2026-12-23 (review item A-16).

'use strict';
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const hex = (b) => Buffer.from(b).toString('hex');
const unhex = (s) => Buffer.from(s, 'hex');
const ascii = (s) => Buffer.from(s, 'ascii');
const u16 = (n) => { const b = Buffer.alloc(2); b.writeUInt16BE(n); return b; };
const u32 = (n) => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
const seq = (start, length) => Buffer.from(Array.from({ length }, (_, i) => (start + i) & 0xff));

// ---------- primitives ----------

function hkdf(ikm, salt, info, length) {
  return Buffer.from(crypto.hkdfSync('sha256', ikm, salt, ascii(info), length));
}

function gcmSeal(key, nonce, plaintext, aad) {
  const cipher = crypto.createCipheriv('aes-256-gcm', key, nonce);
  cipher.setAAD(aad);
  const ciphertext = Buffer.concat([cipher.update(plaintext), cipher.final()]);
  return { ciphertext, tag: cipher.getAuthTag() };
}

function gcmOpen(key, nonce, ciphertext, tag, aad) {
  try {
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, nonce);
    decipher.setAAD(aad);
    decipher.setAuthTag(tag);
    return Buffer.concat([decipher.update(ciphertext), decipher.final()]);
  } catch (error) {
    return null;
  }
}

// ---------- self-tests against published vectors ----------
// If one of these fails, nothing is written: either the tool or the constant
// below is wrong, and the output could not be trusted.

function selfTests() {
  const results = [];
  const check = (name, source, actual, expected) => {
    const ok = actual === expected;
    results.push({ name, source, passed: ok });
    if (!ok) throw new Error(`self-test failed: ${name}\n  got      ${actual}\n  expected ${expected}`);
  };
  // RFC 5869 Appendix A.1.
  check('HKDF-SHA256', 'RFC 5869 A.1',
    hex(crypto.hkdfSync('sha256', Buffer.alloc(22, 0x0b), unhex('000102030405060708090a0b0c'),
      unhex('f0f1f2f3f4f5f6f7f8f9'), 42)),
    '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865');
  // McGrew & Viega, "The Galois/Counter Mode of Operation", test case 14 (AES-256).
  const tc14 = gcmSeal(Buffer.alloc(32), Buffer.alloc(12), Buffer.alloc(16), Buffer.alloc(0));
  check('AES-256-GCM ciphertext', 'GCM spec test case 14', hex(tc14.ciphertext), 'cea7403d4d606b6e074ec5d3baf39d18');
  check('AES-256-GCM tag', 'GCM spec test case 14', hex(tc14.tag), 'd0d1c8a799996bf0265b98b5d48ab919');
  // RFC 4231 test case 2.
  check('HMAC-SHA256', 'RFC 4231 case 2',
    hex(crypto.createHmac('sha256', ascii('Jefe')).update(ascii('what do ya want for nothing?')).digest()),
    '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843');
  // BIP-39 reference vectors (trezor/python-mnemonic vectors.json), entropy <-> mnemonic only.
  check('BIP-39 zero entropy', 'BIP-39 reference vectors', phraseFor(Buffer.alloc(32, 0x00)).join(' '),
    Array(23).fill('abandon').join(' ') + ' art');
  check('BIP-39 all-ones entropy', 'BIP-39 reference vectors', phraseFor(Buffer.alloc(32, 0xff)).join(' '),
    Array(23).fill('zoo').join(' ') + ' vote');
  check('BIP-39 0x7f entropy', 'BIP-39 reference vectors', phraseFor(Buffer.alloc(32, 0x7f)).join(' '),
    'legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth title');
  return results;
}

// ---------- BIP-39 (entropy <-> 24 words only; SECURITY §6.2) ----------

const wordlistPath = path.join(__dirname, '..', 'Spikes', 'PasscodeProbe', 'PasscodeProbe', 'bip39-english.txt');
const wordlistBytes = fs.readFileSync(wordlistPath);
const words = wordlistBytes.toString('utf8').split('\n').map((w) => w.trim()).filter((w) => w.length > 0);
if (words.length !== 2048) throw new Error(`wordlist has ${words.length} words, expected 2048`);

function phraseFor(wrk) {
  if (wrk.length !== 32) throw new Error('WRK must be 32 bytes');
  const checksum = crypto.createHash('sha256').update(wrk).digest().subarray(0, 1);
  const bits = [...Buffer.concat([wrk, checksum])].map((b) => b.toString(2).padStart(8, '0')).join('');
  const out = [];
  for (let i = 0; i < 24; i++) out.push(words[parseInt(bits.slice(i * 11, i * 11 + 11), 2)]);
  return out;
}

/** Returns the 32 bytes, or a failure code. */
function wrkFor(phrase) {
  if (phrase.length !== 24) return { error: 'wordCount' };
  let bits = '';
  for (const word of phrase) {
    const index = words.indexOf(word);
    if (index < 0) return { error: 'unknownWord' };
    bits += index.toString(2).padStart(11, '0');
  }
  const bytes = Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)));
  const wrk = bytes.subarray(0, 32);
  const expected = crypto.createHash('sha256').update(wrk).digest()[0];
  if (bytes[32] !== expected) return { error: 'checksum' };
  return { wrk };
}

// ---------- canonical CBOR (RFC 8949 §4.2.1), only what the formats need ----------

function cborHead(major, n) {
  if (n < 24) return Buffer.from([(major << 5) | n]);
  if (n < 0x100) return Buffer.from([(major << 5) | 24, n]);
  if (n < 0x10000) return Buffer.concat([Buffer.from([(major << 5) | 25]), u16(n)]);
  return Buffer.concat([Buffer.from([(major << 5) | 26]), u32(n)]);
}
const cbor = {
  uint: (n) => cborHead(0, n),
  bytes: (b) => Buffer.concat([cborHead(2, b.length), b]),
  text: (s) => { const b = Buffer.from(s, 'utf8'); return Buffer.concat([cborHead(3, b.length), b]); },
  array: (items) => Buffer.concat([cborHead(4, items.length), ...items]),
  bool: (v) => Buffer.from([v ? 0xf5 : 0xf4]),
  /** pairs: [[encodedKey, encodedValue]]; sorted by the bytes of the encoded key. */
  map: (pairs) => {
    const sorted = [...pairs].sort((a, b) => Buffer.compare(a[0], b[0]));
    return Buffer.concat([cborHead(5, sorted.length), ...sorted.flat()]);
  },
};

// ---------- formats ----------

/** ISO/IEC 7816-4 padding to the next multiple of `block` (SECURITY §5.3). */
function pad(plaintext, block) {
  const padded = Buffer.concat([plaintext, Buffer.from([0x80])]);
  const rest = (block - (padded.length % block)) % block;
  return Buffer.concat([padded, Buffer.alloc(rest)]);
}

function unpad(padded) {
  let i = padded.length - 1;
  while (i >= 0 && padded[i] === 0x00) i--;
  if (i < 0 || padded[i] !== 0x80) return null;
  return padded.subarray(0, i);
}

/** CWE1 (SECURITY §4.1): header(33) ‖ ciphertext ‖ tag(16); AAD = header ‖ context. */
function cwe1Seal(key, keyID, nonce, plaintext, context) {
  const header = Buffer.concat([ascii('CWE'), Buffer.from([0x01, 0x01]), keyID, nonce]);
  if (header.length !== 33) throw new Error('CWE1 header must be 33 bytes');
  const { ciphertext, tag } = gcmSeal(key, nonce, plaintext, Buffer.concat([header, context]));
  return Buffer.concat([header, ciphertext, tag]);
}

function cwe1Open(key, envelope, context) {
  if (envelope.length < 33 + 16) return null;
  if (hex(envelope.subarray(0, 5)) !== '4357450101') return null;
  const header = envelope.subarray(0, 33);
  const nonce = envelope.subarray(21, 33);
  const ciphertext = envelope.subarray(33, envelope.length - 16);
  const tag = envelope.subarray(envelope.length - 16);
  return gcmOpen(key, nonce, ciphertext, tag, Buffer.concat([header, context]));
}

const itemContext = (walletID, itemID, part, schema) =>
  Buffer.concat([ascii('cw/v1/item'), walletID, itemID, Buffer.from([part]), u16(schema)]);

const dekContext = (walletID, dekID, purpose, keyVersion, rootID, generation) =>
  Buffer.concat([ascii('cw/v1/dek'), walletID, dekID, Buffer.from([purpose]), u32(keyVersion), rootID, u32(generation)]);

/** CWS1 (SECURITY §4.3). Segments are written one after another as ciphertext ‖ tag. */
function cws1Seal(ikm, keyID, salt, noncePrefix, segmentSize, plaintext, context) {
  const header = Buffer.concat([ascii('CWS'), Buffer.from([0x01, 0x01]), keyID, salt, noncePrefix, u32(segmentSize)]);
  if (header.length !== 64) throw new Error('CWS1 header must be 64 bytes');
  const fileKey = hkdf(ikm, salt, 'cw/v1/file-key', 32);
  const aad = Buffer.concat([header, context]);
  const segments = [];
  const count = Math.max(1, Math.ceil(plaintext.length / segmentSize));
  for (let i = 0; i < count; i++) {
    const last = i === count - 1;
    const nonce = Buffer.concat([noncePrefix, u32(i), Buffer.from([last ? 0x01 : 0x00])]);
    const { ciphertext, tag } = gcmSeal(fileKey, nonce, plaintext.subarray(i * segmentSize, (i + 1) * segmentSize), aad);
    segments.push(Buffer.concat([ciphertext, tag]));
  }
  return { header, fileKey, segments, stream: Buffer.concat([header, ...segments]) };
}

function cws1Open(ikm, stream, context) {
  if (stream.length < 64 || hex(stream.subarray(0, 5)) !== '4357530101') return null;
  const header = stream.subarray(0, 64);
  const salt = header.subarray(21, 53);
  const noncePrefix = header.subarray(53, 60);
  const segmentSize = header.readUInt32BE(60);
  const fileKey = hkdf(ikm, salt, 'cw/v1/file-key', 32);
  const aad = Buffer.concat([header, context]);
  const body = stream.subarray(64);
  const full = segmentSize + 16;
  const out = [];
  let offset = 0;
  let index = 0;
  for (;;) {
    const remaining = body.length - offset;
    if (remaining < 16) return null;                        // no final segment: truncated
    const last = remaining <= full;
    const segment = body.subarray(offset, offset + (last ? remaining : full));
    const nonce = Buffer.concat([noncePrefix, u32(index), Buffer.from([last ? 0x01 : 0x00])]);
    const plain = gcmOpen(fileKey, nonce, segment.subarray(0, segment.length - 16), segment.subarray(segment.length - 16), aad);
    if (plain === null) return null;
    out.push(plain);
    if (last) break;
    offset += full;
    index += 1;
  }
  return Buffer.concat(out);
}

// ---------- build the vector file ----------

function build() {
  const selfTestResults = selfTests();

  const walletID = seq(0xa0, 16);
  const itemID = seq(0x10, 16);
  const backupID = seq(0xb0, 16);
  const wrk = seq(0x00, 32);
  const otherWRK = seq(0x01, 32);

  // --- recovery (SECURITY §6.2) ---
  const derive = (key) => ({
    rootID: hkdf(key, walletID, 'cw/v1/root-id', 16),
    kekDek: hkdf(key, walletID, 'cw/v1/dek-kek', 32),
    backupKey: hkdf(key, backupID, 'cw/v1/backup-key', 32),
    backupMac: hkdf(key, backupID, 'cw/v1/backup-mac', 32),
  });
  const keys = derive(wrk);
  const otherKeys = derive(otherWRK);
  const phrase = phraseFor(wrk);
  if (hex(wrkFor(phrase).wrk) !== hex(wrk)) throw new Error('phrase does not decode back to WRK');

  const badChecksum = [...phrase];
  badChecksum[23] = badChecksum[23] === 'zoo' ? 'zone' : 'zoo';
  const swapped = [...phrase];
  [swapped[0], swapped[1]] = [swapped[1], swapped[0]];
  const recoveryFailures = [
    { name: 'last word replaced', phrase: badChecksum.join(' '), expected: wrkFor(badChecksum).error },
    { name: 'first two words swapped', phrase: swapped.join(' '), expected: wrkFor(swapped).error || 'decodes to another key' },
    { name: '23 words', phrase: phrase.slice(0, 23).join(' '), expected: wrkFor(phrase.slice(0, 23)).error },
    { name: 'unknown word', phrase: ['kartka', ...phrase.slice(1)].join(' '), expected: wrkFor(['kartka', ...phrase.slice(1)]).error },
  ];
  for (const failure of recoveryFailures) if (!failure.expected) throw new Error('failure case did not fail: ' + failure.name);

  const recovery = {
    walletID: hex(walletID),
    backupID: hex(backupID),
    cases: [wrk, otherWRK, Buffer.alloc(32, 0xff)].map((key) => {
      const d = derive(key);
      return {
        wrk: hex(key), phrase: phraseFor(key).join(' '),
        rootID: hex(d.rootID), kekDek: hex(d.kekDek), backupKey: hex(d.backupKey), backupMacKey: hex(d.backupMac),
      };
    }),
    invalidPhrases: recoveryFailures,
    wrongPhrase: {
      note: 'A valid phrase of another wallet: it decodes, but the derived root_id differs from the stored one, so it must be refused (SECURITY §6.5, BK-04).',
      storedRootID: hex(keys.rootID), phrase: phraseFor(otherWRK).join(' '), derivedRootID: hex(otherKeys.rootID),
    },
  };

  // --- CWE1 item parts (SECURITY §4.1, §5.3) ---
  const dek = seq(0x40, 32);
  const dekID = seq(0xd0, 16);
  const schema = 1;
  const parts = [
    { name: 'header', code: 0x01, nonce: seq(0x01, 12),
      cbor: cbor.map([[cbor.uint(1), cbor.uint(1)], [cbor.uint(2), cbor.text('Сільпо')], [cbor.uint(7), cbor.bool(false)]]) },
    { name: 'body', code: 0x02, nonce: seq(0x21, 12),
      cbor: cbor.map([[cbor.uint(30), cbor.text('0012 3456-789')], [cbor.uint(36), cbor.bool(false)]]) },
    { name: 'secrets', code: 0x03, nonce: seq(0x41, 12),
      cbor: cbor.map([[cbor.uint(50), cbor.text('0421')]]) },
    { name: 'body exactly 255 bytes (padding adds one byte)', code: 0x02, nonce: seq(0x61, 12),
      cbor: cbor.map([[cbor.uint(32), cbor.text('n'.repeat(250))]]) },
    { name: 'body exactly 256 bytes (padding adds a whole block)', code: 0x02, nonce: seq(0x81, 12),
      cbor: cbor.map([[cbor.uint(32), cbor.text('n'.repeat(251))]]) },
  ];
  if (parts[3].cbor.length !== 255 || parts[4].cbor.length !== 256) throw new Error('boundary plaintexts have the wrong length');
  const cwe1 = parts.map((part) => {
    const padded = pad(part.cbor, 256);
    const context = itemContext(walletID, itemID, part.code, schema);
    const envelope = cwe1Seal(dek, dekID, part.nonce, padded, context);
    const opened = cwe1Open(dek, envelope, context);
    if (opened === null || hex(unpad(opened)) !== hex(part.cbor)) throw new Error('CWE1 round trip failed: ' + part.name);
    return {
      name: part.name, key: hex(dek), keyID: hex(dekID), nonce: hex(part.nonce),
      walletID: hex(walletID), itemID: hex(itemID), part: part.code, schemaVersion: schema,
      context: hex(context), plaintextCBOR: hex(part.cbor), plaintextCBORLength: part.cbor.length,
      paddedLength: padded.length, envelope: hex(envelope),
    };
  });

  // Every one of these must fail to open.
  const base = cwe1[0];
  const baseEnvelope = unhex(base.envelope);
  const flip = (buffer, index) => { const copy = Buffer.from(buffer); copy[index] ^= 0x01; return copy; };
  const cwe1Failures = [
    { name: 'opened as the body part', envelope: baseEnvelope, key: dek, context: itemContext(walletID, itemID, 0x02, schema) },
    { name: 'opened for another item', envelope: baseEnvelope, key: dek, context: itemContext(walletID, seq(0x11, 16), 0x01, schema) },
    { name: 'opened for another wallet', envelope: baseEnvelope, key: dek, context: itemContext(seq(0xa1, 16), itemID, 0x01, schema) },
    { name: 'opened as schema version 2', envelope: baseEnvelope, key: dek, context: itemContext(walletID, itemID, 0x01, 2) },
    { name: 'wrong key', envelope: baseEnvelope, key: seq(0x41, 32), context: unhex(base.context) },
    { name: 'key_id changed in the header', envelope: flip(baseEnvelope, 5), key: dek, context: unhex(base.context) },
    { name: 'nonce changed', envelope: flip(baseEnvelope, 21), key: dek, context: unhex(base.context) },
    { name: 'ciphertext changed', envelope: flip(baseEnvelope, 33), key: dek, context: unhex(base.context) },
    { name: 'tag changed', envelope: flip(baseEnvelope, baseEnvelope.length - 1), key: dek, context: unhex(base.context) },
    { name: 'truncated by one byte', envelope: baseEnvelope.subarray(0, baseEnvelope.length - 1), key: dek, context: unhex(base.context) },
    { name: 'unknown version byte', envelope: flip(baseEnvelope, 3), key: dek, context: unhex(base.context) },
  ].map((c) => {
    if (cwe1Open(c.key, c.envelope, c.context) !== null) throw new Error('CWE1 failure case opened: ' + c.name);
    return { name: c.name, key: hex(c.key), context: hex(c.context), envelope: hex(c.envelope), mustFail: true };
  });

  // --- wrapped DEK (SECURITY §6.2) ---
  const purposeItems = 2;
  const keyVersion = 1;
  const generation = 1;
  const wrapNonce = seq(0x90, 12);
  const wrapContext = dekContext(walletID, dekID, purposeItems, keyVersion, keys.rootID, generation);
  const wrapped = cwe1Seal(keys.kekDek, keys.rootID, wrapNonce, dek, wrapContext);
  if (hex(cwe1Open(keys.kekDek, wrapped, wrapContext)) !== hex(dek)) throw new Error('DEK unwrap failed');
  const wrapFailures = [
    { name: 'wrong root generation', key: keys.kekDek,
      context: dekContext(walletID, dekID, purposeItems, keyVersion, keys.rootID, 2) },
    { name: 'wrong purpose (attachments)', key: keys.kekDek,
      context: dekContext(walletID, dekID, 3, keyVersion, keys.rootID, generation) },
    { name: 'wrong key version', key: keys.kekDek,
      context: dekContext(walletID, dekID, purposeItems, 2, keys.rootID, generation) },
    { name: 'KEK of another phrase', key: otherKeys.kekDek, context: wrapContext },
    { name: 'root_id of another phrase in the context', key: keys.kekDek,
      context: dekContext(walletID, dekID, purposeItems, keyVersion, otherKeys.rootID, generation) },
  ].map((c) => {
    if (cwe1Open(c.key, wrapped, c.context) !== null) throw new Error('wrap failure case opened: ' + c.name);
    return { name: c.name, key: hex(c.key), context: hex(c.context), envelope: hex(wrapped), mustFail: true };
  });
  const wrappedDEK = {
    wrk: hex(wrk), walletID: hex(walletID), kekDek: hex(keys.kekDek), rootID: hex(keys.rootID), rootGeneration: generation,
    dek: hex(dek), dekKeyID: hex(dekID), purpose: purposeItems, keyVersion, nonce: hex(wrapNonce),
    context: hex(wrapContext), envelope: hex(wrapped), failures: wrapFailures,
    // SECURITY §4.2: kdf_id "none", so field 4 is absent.
    wrappedKeyCBOR: hex(cbor.map([
      [cbor.uint(1), cbor.uint(1)],
      [cbor.uint(2), cbor.text('A256GCM')],
      [cbor.uint(3), cbor.text('none')],
      [cbor.uint(5), cbor.bytes(dekID)],
      [cbor.uint(6), cbor.uint(purposeItems)],
      [cbor.uint(7), cbor.uint(keyVersion)],
      [cbor.uint(8), cbor.bytes(wrapped)],
    ])),
  };

  // --- CWS1 (SECURITY §4.3) ---
  const fileSalt = seq(0x60, 32);
  const noncePrefix = seq(0x07, 7);
  const attachmentContext = Buffer.concat([ascii('cw/v1/att'), walletID, seq(0xc0, 16)]);
  const segmentSize = 16;   // tiny on purpose, so that a short vector has several segments
  const cws1 = [0, 5, 16, 17, 40].map((length) => {
    const plaintext = seq(0x30, length);
    const sealed = cws1Seal(dek, dekID, fileSalt, noncePrefix, segmentSize, plaintext, attachmentContext);
    const opened = cws1Open(dek, sealed.stream, attachmentContext);
    if (opened === null || hex(opened) !== hex(plaintext)) throw new Error('CWS1 round trip failed at length ' + length);
    return {
      name: `${length} bytes`, ikm: hex(dek), keyID: hex(dekID), salt: hex(fileSalt), noncePrefix: hex(noncePrefix),
      segmentSize, context: hex(attachmentContext), fileKey: hex(sealed.fileKey), plaintext: hex(plaintext),
      header: hex(sealed.header), segments: sealed.segments.map(hex), stream: hex(sealed.stream),
    };
  });
  const long = cws1Seal(dek, dekID, fileSalt, noncePrefix, segmentSize, seq(0x30, 40), attachmentContext);
  const s = long.segments;
  const cws1Failures = [
    { name: 'last segment removed (truncation)', stream: Buffer.concat([long.header, s[0], s[1]]) },
    { name: 'first two segments swapped', stream: Buffer.concat([long.header, s[1], s[0], s[2]]) },
    { name: 'segment repeated (extension)', stream: Buffer.concat([long.header, s[0], s[1], s[1], s[2]]) },
    { name: 'empty final segment appended', stream: Buffer.concat([long.stream,
        cws1Seal(dek, dekID, fileSalt, noncePrefix, segmentSize, Buffer.alloc(0), attachmentContext).segments[0]]) },
    { name: 'segment size changed in the header', stream: (() => { const c = Buffer.from(long.stream); c[63] ^= 0x01; return c; })() },
    { name: 'salt changed in the header', stream: flip(long.stream, 21) },
    { name: 'one ciphertext bit changed', stream: flip(long.stream, 64) },
  ].map((c) => {
    if (cws1Open(dek, c.stream, attachmentContext) !== null) throw new Error('CWS1 failure case opened: ' + c.name);
    return { name: c.name, ikm: hex(dek), context: hex(attachmentContext), stream: hex(c.stream), mustFail: true };
  });
  if (cws1Open(dek, long.stream, Buffer.concat([ascii('cw/v1/att'), walletID, seq(0xc1, 16)])) !== null) {
    throw new Error('CWS1 opened under another context');
  }
  cws1Failures.push({ name: 'opened for another attachment', ikm: hex(dek),
    context: hex(Buffer.concat([ascii('cw/v1/att'), walletID, seq(0xc1, 16)])), stream: hex(long.stream), mustFail: true });

  // --- backup header and MAC (SECURITY §7.1) ---
  const headerCBOR = cbor.map([
    [cbor.uint(1), cbor.uint(1)],
    [cbor.uint(2), cbor.text('2026-12-23T10:00:00Z')],
    [cbor.uint(3), cbor.text('1.0.0')],
    [cbor.uint(4), cbor.uint(1)],
    [cbor.uint(5), cbor.bytes(walletID)],
    [cbor.uint(6), cbor.bytes(backupID)],
    [cbor.uint(7), cbor.bytes(keys.rootID)],
    [cbor.uint(8), cbor.text('CWS1')],
    [cbor.uint(9), cbor.map([
      [cbor.text('kdf'), cbor.text('hkdf-sha256')],
      [cbor.text('info'), cbor.text('cw/v1/backup-key')],
      [cbor.text('salt'), cbor.bytes(backupID)],
    ])],
    [cbor.uint(11), cbor.uint(generation)],
    [cbor.uint(12), cbor.uint(1)],
  ]);
  const prefix = Buffer.concat([ascii('CWBACKUP'), u16(1), u32(headerCBOR.length), headerCBOR]);
  const mac = crypto.createHmac('sha256', keys.backupMac).update(prefix).digest();
  const alteredPrefix = flip(prefix, 14 + 2);
  const backupHeader = {
    wrk: hex(wrk), walletID: hex(walletID), backupID: hex(backupID), rootID: hex(keys.rootID), rootGeneration: generation,
    backupKey: hex(keys.backupKey), macKey: hex(keys.backupMac),
    headerCBOR: hex(headerCBOR), headerLength: headerCBOR.length,
    macInput: hex(prefix), headerMAC: hex(mac), fileStart: hex(Buffer.concat([prefix, mac])),
    payloadContext: hex(Buffer.concat([ascii('cw/v1/backup'), walletID, backupID])),
    failures: [
      { name: 'one header byte changed', macInput: hex(alteredPrefix), headerMAC: hex(mac), mustFail: true,
        correctMACWouldBe: hex(crypto.createHmac('sha256', keys.backupMac).update(alteredPrefix).digest()) },
      { name: 'MAC key of another phrase', macInput: hex(prefix), headerMAC: hex(mac), mustFail: true,
        macKey: hex(otherKeys.backupMac),
        correctMACWouldBe: hex(crypto.createHmac('sha256', otherKeys.backupMac).update(prefix).digest()) },
    ],
  };
  for (const failure of backupHeader.failures) {
    if (failure.correctMACWouldBe === failure.headerMAC) throw new Error('MAC failure case verifies: ' + failure.name);
  }

  return {
    format: 'kartka-crypto-test-vectors',
    version: 1,
    specification: 'docs/SECURITY.md §3.1, §4.1, §4.3, §5.3, §6.2, §7.1',
    generator: 'TestVectors/generate-crypto-v1.js (Node.js built-in crypto / OpenSSL)',
    warning: 'Every key, nonce and phrase in this file is a fixed public test value. Never use any of them for real data.',
    status: 'Produced by an implementation that is independent of the Swift code. NOT yet compared with any Swift implementation, and not reviewed by a cryptographer. The readings under "interpretations" were confirmed by the owner on 2026-12-23.',
    wordlistSHA256: crypto.createHash('sha256').update(wordlistBytes).digest('hex'),
    selfTests: selfTestResults,
    interpretations: [
      'Padding (§5.3): 0x80 is always appended, then 0x00 up to the next multiple of 256. A plaintext whose length is already a multiple of 256 therefore grows by a whole block.',
      'CWE1 AAD (§4.1): the 33 header bytes followed directly by the context bytes, with no length prefix.',
      'Context integers: part is 1 byte; schema_v is u16 big-endian; purpose is 1 byte; key_version and root_generation are u32 big-endian.',
      'CWS1 (§4.3): each segment is stored as ciphertext followed by its 16-byte tag, segments follow the 64-byte header with no length fields; every segment but the last holds exactly segment_size plaintext bytes; an empty plaintext is one empty final segment. A plaintext that is an exact multiple of segment_size ends with a full final segment (no extra empty one).',
      'CWS1 reader: the final segment is the one that reaches the end of the stream; it is opened with last = 0x01.',
      'CWS1 attachment context used here: "cw/v1/att" ‖ walletID ‖ attachmentID. SECURITY.md names the attachment METADATA context ("cw/v1/att-meta") but not this one: it must be fixed in the specification before implementation.',
      'CWS1 test vectors use segment_size = 16 so that short inputs span several segments; the product value is 64 KiB.',
      'Backup header field 9 is a map with text keys; canonical order is by encoded key bytes: "kdf", "info", "salt".',
      'WrappedKey (§4.2) of a wrapped DEK: kdf_id "none" and no field 4; the map has keys 1, 2, 3, 5, 6, 7, 8. Other kdf_id values are not covered.',
    ],
    recovery, cwe1: { seal: cwe1, failures: cwe1Failures }, wrappedDEK, cws1: { seal: cws1, failures: cws1Failures }, backupHeader,
  };
}

const output = JSON.stringify(build(), null, 2) + '\n';
const target = path.join(__dirname, 'crypto-v1.json');
fs.writeFileSync(target, output);
console.log(`wrote ${target} (${output.length} bytes), sha256 ${crypto.createHash('sha256').update(output).digest('hex')}`);
