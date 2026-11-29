// FR Racing Rules – baza danych weekendu (Cloudflare Worker + D1).
// (c) 2026 Maciej Szczepaniak. All rights reserved.
//
// Wymaga w Cloudflare:
//  - bazy D1 podpiętej pod nazwą DB (tabele tworzą się same),
//  - sekretu FRR_KEY – klucz główny: dane własnej ligi i wydawanie kluczy innym serwerom.
//
// Adresy (nagłówek X-FRR-Key z kluczem):
//  GET  /v1/<weekend>            – dane wszystkich kierowców (panel admina)
//  GET  /v1/<weekend>/<kierowca> – dane jednego kierowcy
//  PUT  /v1/<weekend>/<kierowca> – zapis danych kierowcy
//  GET  /admin                   – strona do wydawania kluczy (plik worker/admin.html z GitHuba)
//  GET/POST /admin/keys, DELETE /admin/keys/<id> – lista, nowy klucz, wyłączenie klucza

const MAX_BODY = 65536;
const KEEP_MS = 60 * 24 * 3600 * 1000;
const NAME = /^[A-Za-z0-9._-]{1,80}$/;
let ready = false;

function json(status, obj) {
  return new Response(typeof obj === 'string' ? obj : JSON.stringify(obj), {
    status: status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}

async function sha256(text) {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return Array.from(new Uint8Array(buf)).map(function (b) { return b.toString(16).padStart(2, '0'); }).join('');
}

function randomKey(len) {
  const abc = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const bytes = crypto.getRandomValues(new Uint8Array(len));
  let out = '';
  for (let i = 0; i < len; i++) out += abc[bytes[i] % abc.length];
  return out;
}

async function setup(env) {
  if (ready) return;
  await env.DB.batch([
    env.DB.prepare('CREATE TABLE IF NOT EXISTS servers (id TEXT PRIMARY KEY, name TEXT, key_hash TEXT UNIQUE, created INTEGER, active INTEGER)'),
    env.DB.prepare('CREATE TABLE IF NOT EXISTS records (ns TEXT, event TEXT, driver TEXT, body TEXT, updated INTEGER, PRIMARY KEY (ns, event, driver))'),
  ]);
  ready = true;
}

// Przestrzeń danych dla klucza: 'main' dla klucza głównego, id serwera dla wydanego klucza.
async function namespaceFor(key, env) {
  if (!key) return null;
  if (env.FRR_KEY && key === env.FRR_KEY) return 'main';
  const row = await env.DB.prepare('SELECT id FROM servers WHERE key_hash = ? AND active = 1').bind(await sha256(key)).first();
  return row ? row.id : null;
}

const ADMIN_PAGE_URL = 'https://raw.githubusercontent.com/zepansrpl-creator/fr-racing-rules/main/worker/admin.html';

async function admin(request, env, parts) {
  if (parts.length === 1 && request.method === 'GET') {
    // strona leży w repo na GitHubie (krótszy kod Workera)
    const page = await fetch(ADMIN_PAGE_URL);
    return new Response(await page.text(), { status: page.ok ? 200 : 502, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  }
  if (!env.FRR_KEY || request.headers.get('X-FRR-Key') !== env.FRR_KEY) return json(403, { error: 'bad key' });
  if (parts[1] !== 'keys') return json(404, { error: 'not found' });
  if (request.method === 'GET' && parts.length === 2) {
    const rows = await env.DB.prepare('SELECT s.id, s.name, s.created, s.active, (SELECT COUNT(*) FROM records r WHERE r.ns = s.id) AS records FROM servers s ORDER BY s.created DESC').all();
    return json(200, rows.results.map(function (r) { return { id: r.id, name: r.name, created: r.created, active: r.active === 1, records: r.records }; }));
  }
  if (request.method === 'POST' && parts.length === 2) {
    let name = '';
    try { name = String((await request.json()).name || '').trim().slice(0, 80); } catch (e) { name = ''; }
    if (!name) return json(400, { error: 'no name' });
    const id = 's' + randomKey(10);
    const key = randomKey(28);
    await env.DB.prepare('INSERT INTO servers (id, name, key_hash, created, active) VALUES (?, ?, ?, ?, 1)').bind(id, name, await sha256(key), Date.now()).run();
    return json(200, { id: id, name: name, key: key });
  }
  if (request.method === 'DELETE' && parts.length === 3) {
    await env.DB.prepare('UPDATE servers SET active = 0 WHERE id = ?').bind(parts[2]).run();
    return json(200, { ok: true });
  }
  return json(405, { error: 'method' });
}

export async function handle(request, env) {
  await setup(env);
  const url = new URL(request.url);
  const parts = url.pathname.split('/').filter(Boolean);
  if (parts[0] === 'admin') return admin(request, env, parts);
  if (parts[0] !== 'v1' || parts.length < 2 || parts.length > 3) return json(404, { error: 'not found' });
  const ns = await namespaceFor(request.headers.get('X-FRR-Key'), env);
  if (!ns) return json(403, { error: 'bad key' });
  const event = parts[1];
  const driver = parts[2];
  if (!NAME.test(event) || (driver !== undefined && !NAME.test(driver))) return json(400, { error: 'bad name' });

  if (request.method === 'GET' && driver === undefined) {
    const rows = await env.DB.prepare('SELECT body FROM records WHERE ns = ? AND event = ?').bind(ns, event).all();
    return json(200, '[' + rows.results.map(function (r) { return r.body; }).join(',') + ']');
  }
  if (request.method === 'GET') {
    const row = await env.DB.prepare('SELECT body FROM records WHERE ns = ? AND event = ? AND driver = ?').bind(ns, event, driver).first();
    return row ? json(200, row.body) : json(404, { error: 'no data' });
  }
  if (request.method === 'PUT' && driver !== undefined) {
    const body = await request.text();
    if (body.length > MAX_BODY) return json(413, { error: 'too large' });
    try { JSON.parse(body); } catch (e) { return json(400, { error: 'bad json' }); }
    const now = Date.now();
    await env.DB.prepare('INSERT INTO records (ns, event, driver, body, updated) VALUES (?, ?, ?, ?, ?) ON CONFLICT (ns, event, driver) DO UPDATE SET body = excluded.body, updated = excluded.updated').bind(ns, event, driver, body, now).run();
    if (Math.random() < 0.02) await env.DB.prepare('DELETE FROM records WHERE updated < ?').bind(now - KEEP_MS).run();
    return json(200, { ok: true });
  }
  return json(405, { error: 'method' });
}

export default { fetch: handle };
