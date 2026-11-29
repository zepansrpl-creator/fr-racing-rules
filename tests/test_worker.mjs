// Test Workera na atrapie KV (node tests/test_worker.mjs)
import { handle } from '../worker/worker.js';
let pass = 0, fail = 0;
const check = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL: ' + n); } };
const store = new Map();
const env = { FRR_KEY: 'tajne', FRR: {
  get: async (k) => store.has(k) ? store.get(k) : null,
  put: async (k, v) => { store.set(k, v); },
  list: async ({ prefix }) => ({ keys: [...store.keys()].filter((k) => k.startsWith(prefix)).map((name) => ({ name })) }),
} };
const req = (method, path, body, key = 'tajne') => new Request('https://db.example' + path,
  { method, body, headers: key ? { 'X-FRR-Key': key } : {} });
let r = await handle(req('GET', '/v1/w1/7656'), env);
check('brak danych = 404', r.status === 404);
r = await handle(req('PUT', '/v1/w1/7656', '{"a":1}'), env);
check('zapis', r.status === 200);
r = await handle(req('GET', '/v1/w1/7656'), env);
check('odczyt', r.status === 200 && (await r.text()) === '{"a":1}');
await handle(req('PUT', '/v1/w1/7657', '{"a":2}'), env);
await handle(req('PUT', '/v1/w2/7657', '{"a":3}'), env);
r = await handle(req('GET', '/v1/w1'), env);
const list = JSON.parse(await r.text());
check('lista tylko z tego weekendu', list.length === 2);
r = await handle(req('PUT', '/v1/w1/7656', '{"a":9}', 'zly'), env);
check('zły klucz = 403', r.status === 403);
r = await handle(req('GET', '/v1/w1/7656', undefined, null), env);
check('bez klucza = 403', r.status === 403);
r = await handle(req('PUT', '/v1/w1/7656', '{zepsuty'), env);
check('zły JSON = 400', r.status === 400);
r = await handle(req('PUT', '/v1/w1/a%2Fb', '{}'), env);
check('zła nazwa = 400', r.status === 400);
r = await handle(req('PUT', '/v1/w1/7656', 'x'.repeat(70000)), env);
check('za duży zapis = 413', r.status === 413);
r = await handle(req('DELETE', '/v1/w1/7656'), env);
check('inna metoda = 405', r.status === 405);
check('dane nienaruszone', store.get('w1/7656') === '{"a":1}');
console.log(`worker: pass=${pass} fail=${fail}`);
process.exit(fail ? 1 : 0);
