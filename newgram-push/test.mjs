// node test.mjs
import assert from 'node:assert/strict';
import { webcrypto as crypto } from 'node:crypto';
import worker, { Presence, activityId, base64urlEncode, chatTarget } from './worker.js';

const enc = new TextEncoder();
const concat = (...p) => { const r = new Uint8Array(p.reduce((s, x) => s + x.length, 0)); let o = 0; for (const x of p) { r.set(x, o); o += x.length; } return r; };
const hmac = async (k, d) => new Uint8Array(await crypto.subtle.sign('HMAC', await crypto.subtle.importKey('raw', k, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']), d));
const expand = async (prk, info, n) => (await hmac(prk, concat(info, new Uint8Array([1])))).slice(0, n);
const u16 = (v) => new Uint8Array([v >> 8, v & 255]);

async function subscription(barkKey) {
  const ua = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']);
  const jwk = await crypto.subtle.exportKey('jwk', ua.privateKey);
  const pub = new Uint8Array(await crypto.subtle.exportKey('raw', ua.publicKey));
  const d = Uint8Array.from(Buffer.from(jwk.d, 'base64url'));
  const auth = crypto.getRandomValues(new Uint8Array(16));
  return { pub, auth, token: base64urlEncode(concat(d, pub, auth, enc.encode(barkKey))) };
}

async function senderSecret(sub) {
  const as = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']);
  const asPub = new Uint8Array(await crypto.subtle.exportKey('raw', as.publicKey));
  const uaKey = await crypto.subtle.importKey('raw', sub.pub, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: uaKey }, as.privateKey, 256));
  return { asPub, ecdh };
}

async function aesgcm(key, iv, data) {
  return new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await crypto.subtle.importKey('raw', key, 'AES-GCM', false, ['encrypt']), data));
}

async function encryptAes128gcm(sub, text) {
  const { asPub, ecdh } = await senderSecret(sub);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const ikm = await expand(await hmac(sub.auth, ecdh), concat(enc.encode('WebPush: info\0'), sub.pub, asPub), 32);
  const prk = await hmac(salt, ikm);
  const cek = await expand(prk, enc.encode('Content-Encoding: aes128gcm\0'), 16);
  const nonce = await expand(prk, enc.encode('Content-Encoding: nonce\0'), 12);
  const ct = await aesgcm(cek, nonce, concat(enc.encode(text), new Uint8Array([2, 0, 0])));
  return { body: concat(salt, new Uint8Array([0, 0, 16, 0]), new Uint8Array([65]), asPub, ct), headers: { 'content-encoding': 'aes128gcm' } };
}

async function encryptAesgcm(sub, text) {
  const { asPub, ecdh } = await senderSecret(sub);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const prk = await expand(await hmac(sub.auth, ecdh), enc.encode('Content-Encoding: auth\0'), 32);
  const ctx = concat(enc.encode('P-256\0'), u16(65), sub.pub, u16(65), asPub);
  const sp = await hmac(salt, prk);
  const cek = await expand(sp, concat(enc.encode('Content-Encoding: aesgcm\0'), ctx), 16);
  const nonce = await expand(sp, concat(enc.encode('Content-Encoding: nonce\0'), ctx), 12);
  const ct = await aesgcm(cek, nonce, concat(u16(3), new Uint8Array(3), enc.encode(text)));
  return { body: ct, headers: { 'content-encoding': 'aesgcm', encryption: 'salt=' + base64urlEncode(salt), 'crypto-key': 'dh=' + base64urlEncode(asPub) } };
}

const sent = [];
let refuseJson = false;
globalThis.fetch = async (url, init) => {
  if (init && init.body) {
    sent.push({ url, body: JSON.parse(init.body) });
    return refuseJson ? new Response('{"code":400,"message":"failed to get device token"}', { status: 400 }) : new Response('{}');
  }
  sent.push({ url });
  return new Response('{"code":200}');
};

const objects = new Map();
const env = { PRESENCE: { idFromName: (name) => name, get: (id) => {
  if (!objects.has(id)) {
    const data = new Map();
    const storage = {
      get: async (key) => data.get(key), put: async (key, value) => { data.set(key, structuredClone(value)); },
      delete: async (keys) => { for (const key of [].concat(keys)) { data.delete(key); } },
      list: async ({ prefix = '', limit = Infinity } = {}) => new Map([...data].filter(([key]) => key.startsWith(prefix)).slice(0, limit)),
    };
    objects.set(id, new Presence({ storage }));
  }
  return { fetch: (url, init) => objects.get(id).fetch(new Request(url, init)) };
} } };

for (const encrypt of [encryptAes128gcm, encryptAesgcm]) {
  sent.length = 0;
  const key = 'KEY' + encrypt.name;
  const sub = await subscription(key);
  const push = async (payload) => {
    const { body, headers } = await encrypt(sub, JSON.stringify(payload));
    return worker.fetch(new Request('https://relay.example/p/' + sub.token + '?a=0123456789ab', { method: 'POST', body, headers }), env);
  };
  const message = { loc_key: 'MESSAGE_TEXT', loc_args: ['Alice', 'привет'], custom: { msg_id: '5', from_id: '7' } };
  assert.equal((await push(message)).status, 201);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].body.device_key, key);
  assert.equal(sent[0].body.title, 'Alice');
  assert.equal(sent[0].body.body, 'привет');
  assert.equal(sent[0].body.group, 'Alice');
  assert.equal(sent[0].body.url, 'ayugram://chat?user=7&msg=5&acct=0123456789ab');
  assert.ok(sent[0].body.icon.includes('merphony/Newgram-iOS'));
  await push(message);
  assert.equal(sent.length, 1, 'the same message is shown once');

  const id = await activityId(key);
  const post = (path, body) => worker.fetch(new Request('https://relay.example' + path + id, { method: 'POST', body }), env);
  await post('/active/', '90');
  await push({ ...message, custom: { msg_id: '6', from_id: '7' } });
  assert.equal(sent.length, 1, 'nothing is shown while Newgram is open');
  await post('/active/', '0');
  await push({ ...message, custom: { msg_id: '8', from_id: '7' } });
  assert.equal(sent.length, 2);

  await push({ loc_key: 'MESSAGE_DELETED', custom: { from_id: '7', messages: '8' } });
  assert.equal(sent.at(-1).body.delete, '1', 'a deleted message leaves the notification center');
  const kept = await (await post('/deleted/', JSON.stringify({ barkKey: key }))).json();
  assert.deepEqual(kept.map((entry) => entry.id), ['user7m8'], 'and waits for Newgram, encrypted');
  assert.ok(!JSON.stringify(kept).includes('привет'));
  assert.equal((await post('/deleted/', JSON.stringify({ barkKey: 'someone' }))).status, 400);
}
assert.equal((await worker.fetch(new Request('https://relay.example/p/bad', { method: 'POST', body: 'x' }), env)).status, 400);
assert.equal(await (await worker.fetch(new Request('https://relay.example/'), env)).text(), 'Newgram push relay\n');
console.log('push relay: passed', chatTarget({ from_id: '7' }, 'A').group);
