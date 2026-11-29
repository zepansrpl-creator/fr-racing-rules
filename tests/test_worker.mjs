// Test Workera na atrapie D1 zbudowanej na SQLite z Node (node tests/test_worker.mjs)
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import { handle } from '../worker/worker.js';

// strona admina pobierana z GitHuba – w teście z pliku
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, ...rest) => {
  if (String(url).endsWith('/worker/admin.html')) return new Response(readFileSync(new URL('../worker/admin.html', import.meta.url), 'utf8'));
  return realFetch(url, ...rest);
};

let pass = 0, fail = 0;
const check = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL: ' + n); } };

const sql = new DatabaseSync(':memory:');
function stmt(q, args = []) {
  return {
    bind: (...a) => stmt(q, a),
    first: async () => sql.prepare(q).get(...args) ?? null,
    all: async () => ({ results: sql.prepare(q).all(...args) }),
    run: async () => sql.prepare(q).run(...args),
  };
}
const DB = {
  prepare: (q) => stmt(q),
  batch: async (list) => { for (const s of list) await s.run(); },
};
const env = { FRR_KEY: 'glowny-klucz', DB };
const req = (method, path, body, key = 'glowny-klucz') => new Request('https://db.example' + path,
  { method, body, headers: key ? { 'X-FRR-Key': key, 'Content-Type': 'application/json' } : {} });
const call = async (...a) => { const r = await handle(req(...a), env); return { status: r.status, text: await r.text() }; };

// klucz główny – własna liga
let r = await call('GET', '/v1/w1/7656');
check('brak danych = 404', r.status === 404);
r = await call('PUT', '/v1/w1/7656', '{"a":1}');
check('zapis kluczem głównym', r.status === 200);
r = await call('GET', '/v1/w1/7656');
check('odczyt', r.status === 200 && r.text === '{"a":1}');
await call('PUT', '/v1/w1/7656', '{"a":5}');
r = await call('GET', '/v1/w1/7656');
check('nadpisanie', r.text === '{"a":5}');
await call('PUT', '/v1/w1/7657', '{"a":2}');
await call('PUT', '/v1/w2/7657', '{"a":3}');
r = await call('GET', '/v1/w1');
check('lista tylko z tego weekendu', JSON.parse(r.text).length === 2);

// błędy
check('zły klucz = 403', (await call('PUT', '/v1/w1/7656', '{"a":9}', 'zly')).status === 403);
check('bez klucza = 403', (await call('GET', '/v1/w1/7656', undefined, null)).status === 403);
check('zły JSON = 400', (await call('PUT', '/v1/w1/7656', '{zepsuty')).status === 400);
check('zła nazwa = 400', (await call('PUT', '/v1/w1/a%2Fb', '{}')).status === 400);
check('za duży zapis = 413', (await call('PUT', '/v1/w1/7656', 'x'.repeat(70000))).status === 413);
check('inna metoda = 405', (await call('DELETE', '/v1/w1/7656')).status === 405);
check('dane nienaruszone', (await call('GET', '/v1/w1/7656')).text === '{"a":5}');

// strona admina i wydawanie kluczy
r = await handle(req('GET', '/admin', undefined, null), env);
const page = await r.text();
check('strona /admin bez klucza', r.status === 200 && page.includes('FR Racing Rules'));
const script = page.match(/<script>([\s\S]*)<\/script>/)[1];
let scriptOk = true;
try { new Function(script); } catch (e) { scriptOk = false; console.log(e.message); }
check('skrypt strony admina poprawny', scriptOk);
check('lista kluczy bez klucza głównego = 403', (await call('GET', '/admin/keys', undefined, 'zly')).status === 403);
r = await call('POST', '/admin/keys', '{"name":"Liga Kowalskiego"}');
const k1 = JSON.parse(r.text);
check('nowy klucz', r.status === 200 && k1.key.length === 28 && k1.id.startsWith('s'));
r = await call('POST', '/admin/keys', '{"name":"Inna liga"}');
const k2 = JSON.parse(r.text);
check('bez nazwy = 400', (await call('POST', '/admin/keys', '{"name":"  "}')).status === 400);

// serwery z wydanymi kluczami mają osobne dane
check('serwer 1: zapis', (await call('PUT', '/v1/w1/7656', '{"s":1}', k1.key)).status === 200);
check('serwer 1: swoje dane', (await call('GET', '/v1/w1/7656', undefined, k1.key)).text === '{"s":1}');
check('serwer 2: nie widzi danych serwera 1', (await call('GET', '/v1/w1/7656', undefined, k2.key)).status === 404);
check('liga główna: nie widzi danych serwera 1', (await call('GET', '/v1/w1/7656')).text === '{"a":5}');
check('serwer 1: lista tylko swoich', JSON.parse((await call('GET', '/v1/w1', undefined, k1.key)).text).length === 1);
r = await call('GET', '/admin/keys');
const list = JSON.parse(r.text);
check('lista kluczy z liczbą rekordów', list.length === 2 && list.find((s) => s.id === k1.id).records === 1);
check('klucz nie jest zapisany jawnie', !JSON.stringify(sql.prepare('SELECT * FROM servers').all()).includes(k1.key));

// wyłączenie klucza
check('wyłączenie klucza', (await call('DELETE', '/admin/keys/' + k1.id)).status === 200);
check('wyłączony klucz = 403', (await call('GET', '/v1/w1/7656', undefined, k1.key)).status === 403);
check('drugi klucz działa dalej', (await call('PUT', '/v1/w1/1', '{}', k2.key)).status === 200);
check('wydany klucz nie otwiera panelu', (await call('GET', '/admin/keys', undefined, k2.key)).status === 403);

console.log(`worker: pass=${pass} fail=${fail}`);
process.exit(fail ? 1 : 0);
