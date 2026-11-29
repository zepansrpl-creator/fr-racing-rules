// FR Racing Rules – baza danych weekendu (Cloudflare Worker + KV).
// (c) 2026 Maciej Szczepaniak. All rights reserved.
//
// Wymaga w Cloudflare:
//  - przestrzeni KV podpiętej pod nazwą FRR,
//  - sekretu FRR_KEY (ten sam tekst co STORE_KEY w konfiguracji serwera).
//
// Adresy:
//  GET  /v1/<weekend>            – lista danych wszystkich kierowców (panel admina)
//  GET  /v1/<weekend>/<kierowca> – dane jednego kierowcy
//  PUT  /v1/<weekend>/<kierowca> – zapis danych kierowcy

const MAX_BODY = 64 * 1024;          // największy zapis (bajty)
const KEEP_SECONDS = 60 * 24 * 3600; // dane znikają po 60 dniach
const NAME = /^[A-Za-z0-9._-]{1,80}$/;

function reply(status, body) {
  return new Response(body === undefined ? '' : body, {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}

export async function handle(request, env) {
  const url = new URL(request.url);
  const parts = url.pathname.split('/').filter(Boolean);
  if (parts[0] !== 'v1' || parts.length < 2 || parts.length > 3) return reply(404, '{"error":"not found"}');
  if (!env.FRR_KEY || request.headers.get('X-FRR-Key') !== env.FRR_KEY) return reply(403, '{"error":"bad key"}');
  const [, event, driver] = parts;
  if (!NAME.test(event) || (driver !== undefined && !NAME.test(driver))) return reply(400, '{"error":"bad name"}');

  if (request.method === 'GET' && driver === undefined) {
    const list = await env.FRR.list({ prefix: event + '/' });
    const items = await Promise.all(list.keys.map((k) => env.FRR.get(k.name)));
    return reply(200, '[' + items.filter(Boolean).join(',') + ']');
  }
  if (request.method === 'GET') {
    const value = await env.FRR.get(event + '/' + driver);
    return value === null ? reply(404, '{"error":"no data"}') : reply(200, value);
  }
  if (request.method === 'PUT' && driver !== undefined) {
    const body = await request.text();
    if (body.length > MAX_BODY) return reply(413, '{"error":"too large"}');
    try { JSON.parse(body); } catch { return reply(400, '{"error":"bad json"}'); }
    await env.FRR.put(event + '/' + driver, body, { expirationTtl: KEEP_SECONDS });
    return reply(200, '{"ok":true}');
  }
  return reply(405, '{"error":"method"}');
}

export default { fetch: handle };
