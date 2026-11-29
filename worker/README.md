# Własna baza FR Racing Rules (Cloudflare) / Your own database

Własna baza jest potrzebna tylko wtedy, gdy nie chcesz korzystać ze wspólnej bazy autora. Wystarczy darmowy plan Cloudflare.
You only need your own database if you don't want to use the author's shared one. The free Cloudflare plan is enough.

## PL

1. Załóż konto na https://dash.cloudflare.com (darmowe).
2. **Storage & Databases → D1 SQLite Database → Create**. Nazwa: `frr`. Tabele utworzą się same.
3. **Compute (Workers) → Workers & Pages → Create → Start with Hello World**. Nazwa: `frr`. Kliknij **Deploy**.
4. **Edit code**: usuń wszystko, wklej zawartość [`worker.js`](worker.js) i kliknij **Deploy**.
5. W Workerze: **Settings → Bindings → Add binding → D1 database**. Nazwa zmiennej `DB`, baza `frr`. Zapisz.
6. **Settings → Variables and Secrets → Add**. Typ **Secret**, nazwa `FRR_KEY`, wartość: dowolny długi tekst (np. 30 losowych liter i cyfr). Zapisz. To jest klucz główny.
7. W konfiguracji serwera wpisz `STORE_URL` (adres Workera, np. `https://frr.twoja-nazwa.workers.dev`) i `STORE_KEY` = klucz główny.

Sprawdzenie: otwórz `https://frr.twoja-nazwa.workers.dev/admin` i zaloguj się kluczem głównym. Na tej stronie możesz też wydawać klucze innym serwerom.

## EN

1. Create a free account at https://dash.cloudflare.com.
2. **Storage & Databases → D1 SQLite Database → Create**. Name: `frr`. Tables are created automatically.
3. **Compute (Workers) → Workers & Pages → Create → Start with Hello World**. Name: `frr`. Click **Deploy**.
4. **Edit code**: delete everything, paste [`worker.js`](worker.js), click **Deploy**.
5. In the Worker: **Settings → Bindings → Add binding → D1 database**. Variable name `DB`, database `frr`. Save.
6. **Settings → Variables and Secrets → Add**. Type **Secret**, name `FRR_KEY`, value any long text (e.g. 30 random letters and digits). Save. This is the main key.
7. In the server config set `STORE_URL` (the Worker address, e.g. `https://frr.your-name.workers.dev`) and `STORE_KEY` = the main key.

Check: open `https://frr.your-name.workers.dev/admin` and log in with the main key. You can also create keys for other servers there.
