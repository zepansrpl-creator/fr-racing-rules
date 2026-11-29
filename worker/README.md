# Baza danych FR Racing Rules (Cloudflare) / Database setup

Darmowy plan Cloudflare w zupełności wystarcza. / The free Cloudflare plan is more than enough.

## PL

1. Załóż konto na https://dash.cloudflare.com (darmowe).
2. **Storage & Databases → KV → Create**. Nazwa: `frr`.
3. **Compute (Workers) → Workers & Pages → Create → Create Worker** (Hello World). Nazwa: `frr`. Kliknij **Deploy**.
4. **Edit code**: usuń wszystko, wklej zawartość [`worker.js`](worker.js) i kliknij **Deploy**.
5. W Workerze: **Settings → Bindings → Add → KV namespace**. Nazwa zmiennej `FRR`, przestrzeń `frr`. Zapisz.
6. **Settings → Variables and Secrets → Add**. Typ **Secret**, nazwa `FRR_KEY`, wartość dowolny długi tekst (np. 30 losowych znaków). Zapisz. Ten sam tekst wpisz jako `STORE_KEY` w konfiguracji serwera.
7. Skopiuj adres Workera (np. `https://frr.twoja-nazwa.workers.dev`) i wpisz go jako `STORE_URL`.

Sprawdzenie: otwórz w przeglądarce `https://frr.twoja-nazwa.workers.dev/v1/test`. Odpowiedź `{"error":"bad key"}` oznacza, że baza działa (przeglądarka nie podaje klucza).

## EN

1. Create a free account at https://dash.cloudflare.com.
2. **Storage & Databases → KV → Create**. Name: `frr`.
3. **Compute (Workers) → Workers & Pages → Create → Create Worker** (Hello World). Name: `frr`. Click **Deploy**.
4. **Edit code**: delete everything, paste [`worker.js`](worker.js), click **Deploy**.
5. In the Worker: **Settings → Bindings → Add → KV namespace**. Variable name `FRR`, namespace `frr`. Save.
6. **Settings → Variables and Secrets → Add**. Type **Secret**, name `FRR_KEY`, value any long text (e.g. 30 random characters). Save. Use the same text as `STORE_KEY` in the server config.
7. Copy the Worker address (e.g. `https://frr.your-name.workers.dev`) and use it as `STORE_URL`.

Check: open `https://frr.your-name.workers.dev/v1/test` in a browser. `{"error":"bad key"}` means the database works (the browser doesn't send the key).
