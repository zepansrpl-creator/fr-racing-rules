# FR Racing Rules

Skrypt online CSP dla serwerów Assetto Corsa (ACSM, w tym Race Weekend) z zasadami weekendu wyścigowego:

| Zasada | Jak działa |
|---|---|
| **Parc fermé** | Wyścig zaczyna się na komplecie opon, na którym kierowca zrobił najlepszy czas w kwalifikacjach. Zużycie jest takie, jakie miały te opony, gdy kierowca ostatni raz wrócił na nich do boksu. Mieszanka musi być ta sama. Kierowca bez czasu w kwalifikacjach dostaje nowe opony bez kary. |
| **Blokada setupu** | W wyścigu obowiązuje setup z najlepszego okrążenia w kwalifikacjach. Wolno zmienić tylko paliwo, ciśnienie w oponach i balans hamulców (do ustawienia). Kierowca z innym setupem widzi przed startem ostrzeżenie i może wrócić do właściwego. Jeśli tego nie zrobi, w chwili startu zostaje przeniesiony do alei i startuje z pit lane. |
| **Limit kompletów opon** | Limit łączny albo na mieszanki, liczony na cały weekend albo na każdą sesję. Po wyczerpaniu limitu kierowca nie wyjedzie z boksu na nowym komplecie. W oknie skryptu wybiera jeden ze swoich używanych kompletów, który ma takie zużycie, jak przy ostatnim zjeździe do boksu. |

Dane z treningu i kwalifikacji trafiają do małej darmowej bazy w sieci (Cloudflare). Dzięki temu zasady działają mimo restartu serwera między sesjami Race Weekendu.

Skrypt działa razem z **FR Standing Start**. Kierowca przeniesiony do alei za zły setup jest dla FR Standing Start zwykłym startującym z boksu: dostaje własne światło na wyjeździe z alei.

## Instalacja

### 1. Baza danych (raz)

Potrzebne jest darmowe konto Cloudflare. Pełna instrukcja jest w [worker/README.md](worker/README.md). W skrócie:
1. Utwórz Workera i wklej kod z `worker/worker.js`.
2. Utwórz przestrzeń KV i podepnij ją do Workera pod nazwą `FRR`.
3. Dodaj sekret `FRR_KEY`, czyli dowolny długi tekst (to jest klucz bazy).
4. Skopiuj adres Workera, np. `https://frr.twoja-nazwa.workers.dev`.

### 2. Serwer (ACSM → Extra Options)

Wpisz to samo we **wszystkich sesjach** weekendu (trening, kwalifikacje, wyścig):

```ini
[SCRIPT_...]
SCRIPT = "https://raw.githubusercontent.com/zepansrpl-creator/fr-racing-rules/v0.1.0/fr_racing_rules.lua"

[FR_RACING_RULES]
LANGUAGE = PL
STORE_URL = https://frr.twoja-nazwa.workers.dev
STORE_KEY = ten-sam-tekst-co-FRR_KEY
EVENT_ID = liga-runda-5
TYRE_SETS = 4
```

Sekcję `[SCRIPT_...]` wpisz dokładnie tak, z trzema kropkami. Jeśli używasz też FR Standing Start, to będą dwie takie sekcje, każda z własnym adresem.

**`EVENT_ID` zmieniaj przy każdym nowym weekendzie** (np. `liga-runda-6`). Wszystkie sesje jednego weekendu muszą mieć ten sam `EVENT_ID`. Bez tego ustawienia skrypt sam tworzy nazwę z nazwy serwera, toru i daty (UTC), co psuje się, jeśli kwalifikacje i wyścig wypadną po różnych stronach północy UTC.

## Ustawienia `[FR_RACING_RULES]`

| Klucz | Domyślnie | Opis |
|---|---|---|
| `LANGUAGE` | `EN` | `EN` albo `PL`. Kierowca może przełączyć u siebie. |
| `STORE_URL` | – | adres Workera Cloudflare. Bez niego zasady nie działają. |
| `STORE_KEY` | – | klucz bazy, ten sam co sekret `FRR_KEY` w Cloudflare |
| `EVENT_ID` | auto | nazwa weekendu, wspólna dla wszystkich sesji |
| `PARC_FERME` | `1` | `1` = start wyścigu na oponach z kwalifikacji, `0` = wyłączone |
| `SETUP_LOCK` | `1` | `1` = setup z kwalifikacji w wyścigu, `0` = wyłączone |
| `SETUP_FREE` | `FUEL,PRESSURE_*,FRONT_BIAS` | pozycje setupu, które wolno zmienić; `*` na końcu = wszystkie zaczynające się tak |
| `TYRE_SETS` | `0` | limit wszystkich kompletów, `0` = bez limitu |
| `TYRE_SETS_COMPOUNDS` | – | limity na mieszanki, np. `S:3,M:2,H:2`. Nazwy jak w grze (krótkie). |
| `TYRE_SETS_SCOPE` | `WEEKEND` | `WEEKEND` = limit na cały weekend, `SESSION` = osobno w każdej sesji |
| `CHAT_PREFIX` | `FRR>` | początek wpisów skryptu na czacie |

Nazwy pozycji setupu (np. `CAMBER_LF`, `ARB_FRONT`) są takie jak w pliku setupu auta. Lista jest widoczna w oknie skryptu testowego.

## Jak liczone są komplety

- Każde nowe opony liczą się jako komplet: opony na początku treningu i kwalifikacji oraz każda wymiana opon w boksie.
- Wyścig zaczyna się na komplecie z kwalifikacji (parc fermé), więc nie jest to nowy komplet.
- Kierowca bez czasu w kwalifikacjach zaczyna wyścig na nowych oponach. Liczą się one do puli, ale nie są blokowane.
- Używany komplet wybiera się w oknie **„FR Racing Rules”** (menu dodatków czatu), stojąc w swoim boksie. Lista pokazuje tylko komplety mieszanki, która jest aktualnie założona. Założenie używanego kompletu nie zużywa limitu.

## Okna

- **FR Racing Rules** (każdy kierowca): weekend, stan bazy, najlepszy czas z kwalifikacji, stan setupu, lista kompletów z przebiegiem, przycisk „Załóż”.
- **FR Racing Rules – admin**: dane wszystkich kierowców z bazy (najlepszy czas, opony do parc fermé, liczba kompletów).

## Bezpieczeństwo

Klucz `STORE_KEY` jest w konfiguracji serwera, którą CSP wysyła do każdego kierowcy. Osoba znająca się na rzeczy mogłaby go wyciągnąć i zmienić swoje dane w bazie. Na ligę wśród znajomych to wystarcza. Wszystkie kary trafiają na czat z prefiksem `FRR>`, więc admin je widzi.

## Testy

```sh
./run_tests.sh
```

Testy logiki, symulacja całego weekendu na atrapie CSP i test Workera.

## Licencja

© 2026 Maciej Szczepaniak. Wszelkie prawa zastrzeżone – patrz plik [LICENSE](LICENSE).

Każdy może za darmo używać skryptu na swoim serwerze, wczytując go z oficjalnego adresu na GitHubie. Bez pisemnej zgody autora nie wolno go przerabiać, publikować w innym miejscu, dołączać do innych modów ani sprzedawać.
