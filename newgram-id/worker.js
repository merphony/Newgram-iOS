// Newgram ID (Cloudflare Worker): one list of Newgram accounts for the desktop and the iPhone client.
//
// An account proves itself with the data Telegram signs for the bot's mini app, so nobody can take the
// UID or the badge of someone else. The UID belongs to the Telegram account, not to the device.
// Stored: account id, UID, role, "hide my badge", kinds of clients and the date. No names, no phones.
//
//   GET    /v1/config    the bot whose mini app signs the account
//   POST   /v1/register  { initData, platform, hidden? } -> { token, uid, role, hidden, platforms }
//   GET    /v1/badges    everyone who has not hidden the badge: { users: [[id, uid, role], ...], emoji }
//   POST   /v1/emoji     { member, owner }: custom emoji with the badges, only the owner can set them
//   POST   /v1/hidden    { hidden }
//   DELETE /v1/me        forgets the account; its UID is never given to anyone else

const encoder = new TextEncoder();
const LOGIN_MAX_AGE = 60 * 60;
const TOKEN_LIFE = 90 * 24 * 60 * 60;
const MAX_BODY = 8192;
const PLATFORMS = { windows: 1, ios: 2, linux: 4, macos: 8 };
const OWNER_UID = 1;
const ROLE_OWNER = 'owner';
const ROLE_MEMBER = 'member';

const hex = (bytes) => [...new Uint8Array(bytes)].map((byte) => byte.toString(16).padStart(2, '0')).join('');

async function hmac(key, text) {
  const imported = await crypto.subtle.importKey('raw', typeof key === 'string' ? encoder.encode(key) : key, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return crypto.subtle.sign('HMAC', imported, encoder.encode(text));
}

// A secret typed in a console may come with a line break or a BOM.
const cleanToken = (value) => String(value || '').replace(/[^\w:-]/g, '');

function sameText(a, b) {
  if (a.length !== b.length) {
    return false;
  }
  let difference = 0;
  for (let index = 0; index < a.length; index++) {
    difference |= a.charCodeAt(index) ^ b.charCodeAt(index);
  }
  return difference === 0;
}

// https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app
export async function readLogin(initData, botToken, now) {
  if (typeof initData !== 'string' || !initData || initData.length > MAX_BODY) {
    return null;
  }
  const params = new URLSearchParams(initData);
  const hash = params.get('hash') || '';
  params.delete('hash');
  const pairs = [...params.entries()];
  if (new Set(pairs.map(([key]) => key)).size !== pairs.length) {
    return null;
  }
  const check = pairs.map(([key, value]) => key + '=' + value).sort().join('\n');
  const expected = hex(await hmac(await hmac('WebAppData', botToken), check));
  if (!sameText(expected, hash)) {
    return null;
  }
  const date = Number(params.get('auth_date'));
  if (!Number.isInteger(date) || date > now + 300 || now - date > LOGIN_MAX_AGE) {
    return null;
  }
  try {
    const user = JSON.parse(params.get('user') || 'null');
    if (!user || !Number.isSafeInteger(user.id) || user.id <= 0 || user.is_bot) {
      return null;
    }
    return { id: user.id, username: typeof user.username === 'string' ? user.username.toLowerCase() : '' };
  } catch {
    return null;
  }
}

async function sign(botToken, text) {
  return hex(await hmac('newgram-id|' + botToken, text));
}

export async function makeToken(id, botToken, now) {
  const text = id + '.' + (now + TOKEN_LIFE);
  return text + '.' + await sign(botToken, text);
}

export async function readToken(header, botToken, now) {
  const match = /^Bearer (\d{1,16})\.(\d{1,12})\.([0-9a-f]{64})$/.exec(header || '');
  if (!match || Number(match[2]) < now) {
    return 0;
  }
  return sameText(await sign(botToken, match[1] + '.' + match[2]), match[3]) ? Number(match[1]) : 0;
}

function json(value, status = 200, headers = {}) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'private, no-store', ...headers },
  });
}

const fail = (error, status) => json({ error }, status);

async function readBody(request) {
  const text = await request.text();
  if (text.length > MAX_BODY) {
    return null;
  }
  try {
    const value = JSON.parse(text);
    return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
  } catch {
    return null;
  }
}

async function telegram(env, method, params) {
  const response = await fetch('https://api.telegram.org/bot' + env.BOT_TOKEN + '/' + method, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(params || {}),
    signal: AbortSignal.timeout(10000),
  });
  const answer = await response.json();
  if (!answer.ok) {
    throw new Error(method + ' failed');
  }
  return answer.result;
}

export class Registry {
  constructor(state, env) {
    this.env = { ...env, BOT_TOKEN: cleanToken(env.BOT_TOKEN) };
    this.sql = state.storage.sql;
    this.storage = state.storage;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY,
        uid INTEGER NOT NULL UNIQUE,
        role TEXT NOT NULL,
        hidden INTEGER NOT NULL DEFAULT 0,
        platforms INTEGER NOT NULL DEFAULT 0,
        created INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    `);
  }

  get(key) {
    const row = this.sql.exec('SELECT value FROM meta WHERE key = ?', key).toArray()[0];
    return row ? row.value : null;
  }

  set(key, value) {
    this.sql.exec('INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value', key, String(value));
  }

  changed() {
    this.set('version', Number(this.get('version') || 0) + 1);
  }

  user(id) {
    return this.sql.exec('SELECT uid, role, hidden, platforms FROM users WHERE id = ?', id).toArray()[0] || null;
  }

  // The bot's menu button has to open this worker: Telegram signs accounts only for that page.
  async config(origin) {
    const page = origin + '/app';
    const token = hex(await crypto.subtle.digest('SHA-256', encoder.encode(this.env.BOT_TOKEN)));
    const ready = token + '|' + page;
    if (this.get('ready') !== ready) {
      const me = await telegram(this.env, 'getMe');
      await telegram(this.env, 'setChatMenuButton', { menu_button: { type: 'web_app', text: 'Newgram ID', web_app: { url: page } } });
      this.set('bot', me.username);
      this.set('ready', ready);
    }
    return { bot: this.get('bot'), page };
  }

  register({ id, username, platform, hidden }) {
    return this.storage.transactionSync(() => {
      const existing = this.user(id);
      const owner = (this.env.OWNER_USERNAME || '').toLowerCase();
      const claims = !!owner && username === owner && !this.get('owner');
      const mask = PLATFORMS[platform] || 0;
      if (existing && !claims) {
        const hide = typeof hidden === 'boolean' ? Number(hidden) : existing.hidden;
        const platforms = existing.platforms | mask;
        if (hide !== existing.hidden || platforms !== existing.platforms) {
          this.sql.exec('UPDATE users SET hidden = ?, platforms = ? WHERE id = ?', hide, platforms, id);
          if (hide !== existing.hidden) {
            this.changed();
          }
        }
        return this.view(id);
      }
      const platforms = (existing ? existing.platforms : 0) | mask;
      const hide = typeof hidden === 'boolean' ? Number(hidden) : existing ? existing.hidden : 0;
      let uid = OWNER_UID;
      const role = claims || this.get('owner') === String(id) ? ROLE_OWNER : ROLE_MEMBER;
      if (claims) {
        this.set('owner', id);
      }
      if (role === ROLE_MEMBER) {
        uid = Number(this.get('last') || OWNER_UID) + 1;
        this.set('last', uid);
      }
      this.sql.exec('DELETE FROM users WHERE id = ?', id);
      this.sql.exec('INSERT INTO users (id, uid, role, hidden, platforms, created) VALUES (?, ?, ?, ?, ?, ?)', id, uid, role, hide, platforms, Math.floor(Date.now() / 1000));
      this.changed();
      return this.view(id);
    });
  }

  view(id) {
    const row = this.user(id);
    return row && {
      uid: row.uid,
      role: row.role,
      hidden: !!row.hidden,
      platforms: Object.keys(PLATFORMS).filter((name) => row.platforms & PLATFORMS[name]),
    };
  }

  async fetch(request) {
    const path = new URL(request.url).pathname;
    const body = request.method === 'POST' ? await request.json() : {};
    if (path === '/config') {
      return json(await this.config(body.origin));
    }
    if (path === '/register') {
      return json(this.register(body));
    }
    if (!this.user(body.id)) {
      return fail('unknown account', 401);
    }
    if (path === '/hidden') {
      return json(this.register({ id: body.id, username: '', hidden: body.hidden }));
    }
    if (path === '/emoji') {
      if (this.user(body.id).role !== ROLE_OWNER) {
        return fail('only for the owner', 403);
      }
      this.set('emoji', JSON.stringify({ member: body.member, owner: body.owner }));
      this.changed();
      return json({ ok: true });
    }
    if (path === '/forget') {
      this.sql.exec('DELETE FROM users WHERE id = ?', body.id);
      this.changed();
      return json({ ok: true });
    }
    const tag = '"' + (this.get('version') || 0) + '"';
    if (body.tag === tag) {
      return new Response(null, { status: 304, headers: { etag: tag } });
    }
    const users = this.sql.exec('SELECT id, uid, role FROM users WHERE hidden = 0 ORDER BY uid').toArray();
    return json({ users: users.map((user) => [user.id, user.uid, user.role]), emoji: JSON.parse(this.get('emoji') || 'null') }, 200, { etag: tag });
  }
}

const PAGE = `<!DOCTYPE html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Newgram ID</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font:16px/1.5 system-ui,sans-serif;background:#17131f;color:#fff;text-align:center}main{padding:32px;max-width:340px}a{color:#c3a6ff}</style>
<main><h1>Newgram ID</h1><p>UID и значок выдаются сами, когда вы входите в Newgram. Они одни и те же на ПК и на iPhone.</p><p><a href="https://t.me/NewgramDesktop">Канал Newgram</a></p></main></html>`;

export default {
  async fetch(request, bindings) {
    const env = { ...bindings, BOT_TOKEN: cleanToken(bindings.BOT_TOKEN) };
    const url = new URL(request.url);
    const route = request.method + ' ' + url.pathname;
    if (route === 'GET /app' || route === 'GET /') {
      return new Response(PAGE, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=3600' } });
    }
    if (!env.BOT_TOKEN) {
      return fail('the bot is not set up', 503);
    }
    const registry = env.REGISTRY.get(env.REGISTRY.idFromName('main'));
    const ask = (path, body) => registry.fetch('https://registry.invalid' + path, { method: 'POST', body: JSON.stringify(body) });
    const now = Math.floor(Date.now() / 1000);
    try {
      if (route === 'GET /v1/config') {
        return await ask('/config', { origin: url.origin });
      }
      if (route === 'POST /v1/register') {
        const body = await readBody(request);
        const login = body && await readLogin(body.initData, env.BOT_TOKEN, now);
        if (!login) {
          return fail('bad login', 401);
        }
        const answer = await ask('/register', { ...login, platform: String(body.platform || ''), hidden: body.hidden });
        return json({ ...await answer.json(), id: login.id, token: await makeToken(login.id, env.BOT_TOKEN, now) });
      }
      const id = await readToken(request.headers.get('authorization'), env.BOT_TOKEN, now);
      if (!id) {
        return fail('sign in first', 401);
      }
      if (route === 'GET /v1/badges') {
        return await ask('/badges', { id, tag: request.headers.get('if-none-match') });
      }
      if (route === 'POST /v1/hidden') {
        const body = await readBody(request);
        return body && typeof body.hidden === 'boolean' ? await ask('/hidden', { id, hidden: body.hidden }) : fail('bad request', 400);
      }
      if (route === 'POST /v1/emoji') {
        const body = await readBody(request);
        const valid = (value) => typeof value === 'string' && /^[1-9]\d{5,19}$/.test(value);
        return body && valid(body.member) && valid(body.owner) ? await ask('/emoji', { id, member: body.member, owner: body.owner }) : fail('bad request', 400);
      }
      if (route === 'DELETE /v1/me') {
        return await ask('/forget', { id });
      }
    } catch {
      return fail('try again later', 502);
    }
    return fail('not found', 404);
  },
};
