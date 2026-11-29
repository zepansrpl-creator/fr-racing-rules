# FR Racing Rules

Skrypt online CSP dla serwerów Assetto Corsa (ACSM, w tym Race Weekend) z zasadami weekendu wyścigowego:

| Zasada | Jak działa |
|---|---|
| **Parc fermé** | Wyścig zaczyna się na komplecie opon, na którym kierowca zrobił najlepszy czas w kwalifikacjach. Zużycie jest takie, jakie miały te opony, gdy kierowca ostatni raz wrócił na nich do boksu. Mieszanka musi być ta sama. Kierowca bez czasu w kwalifikacjach dostaje nowe opony bez kary. |
| **Blokada setupu** | W wyścigu obowiązuje setup z najlepszego okrążenia w kwalifikacjach. Wolno zmienić tylko paliwo, ciśnienie w oponach i balans hamulców (do ustawienia). Kierowca z innym setupem widzi przed startem ostrzeżenie i może wrócić do właściwego. Jeśli tego nie zrobi, w chwili startu zostaje przeniesiony do alei i startuje z pit lane. |
| **Limit kompletów opon** | Limit łączny albo na mieszanki, liczony na cały weekend albo na każdą sesję. Po wyczerpaniu limitu kierowca nie wyjedzie z boksu na nowym komplecie. W oknie skryptu wybiera jeden ze swoich używanych kompletów, który ma takie zużycie, jak przy ostatnim zjeździe do boksu. |

Dane z treningu i kwalifikacji trafiają do bazy w sieci (Cloudflare). Dzięki temu zasady działają mimo restartu serwera między sesjami Race Weekendu. Można korzystać ze wspólnej bazy autora (wystarczy klucz) albo postawić własną.

Skrypt działa razem z **FR Standing Start**. Kierowca przeniesiony do alei za zły setup jest dla FR Standing Start zwykłym startującym z boksu: dostaje własne światło na wyjeździe z alei.

## Instalacja

### 1. Baza danych – jedna z dwóch dróg

**A. Wspólna baza autora (najprościej).** Poproś autora o klucz serwera (Patreon: https://www.patreon.com/frmods). Adres bazy jest ustawiony domyślnie, wpisujesz tylko `STORE_KEY`.

**B. Własna baza.** Darmowe konto Cloudflare i ok. 10 minut, instrukcja w [worker/README.md](worker/README.md). Wtedy dodatkowo wpisujesz `STORE_URL` ze swoim adresem, a `STORE_KEY` to Twój `FRR_KEY`.

### 2. Serwer (ACSM → Extra Options)

Wpisz to samo we **wszystkich sesjach** weekendu (trening, kwalifikacje, wyścig):

```ini
[SCRIPT_...]
SCRIPT = "https://raw.githubusercontent.com/zepansrpl-creator/fr-racing-rules/v0.2.0/fr_racing_rules.lua"

[FR_RACING_RULES]
LANGUAGE = PL
STORE_KEY = twoj-klucz-serwera
EVENT_ID = liga-runda-5
TYRE_SETS = 4
```

Sekcję `[SCRIPT_...]` wpisz dokładnie tak, z trzema kropkami. Jeśli używasz też FR Standing Start, to będą dwie takie sekcje, każda z własnym adresem.

**`EVENT_ID` zmieniaj przy każdym nowym weekendzie** (np. `liga-runda-6`). Wszystkie sesje jednego weekendu muszą mieć ten sam `EVENT_ID`. Bez tego ustawienia skrypt sam tworzy nazwę z nazwy serwera, toru i daty (UTC), co psuje się, jeśli kwalifikacje i wyścig wypadną po różnych stronach północy UTC.

## Ustawienia `[FR_RACING_RULES]`

| Klucz | Domyślnie | Opis |
|---|---|---|
| `LANGUAGE` | `EN` | `EN` albo `PL`. Kierowca może przełączyć u siebie. |
| `STORE_URL` | wspólna baza autora | adres bazy; zmieniasz tylko przy własnej bazie |
| `STORE_KEY` | – | klucz serwera (od autora) albo `FRR_KEY` własnej bazy. Bez niego zasady nie działają. |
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
- **FR Racing Rules – admin**: dane wszystkich kierowców z bazy (najlepszy czas, opony do parc fermé, liczba kompletów). Lista odświeża się przy otwarciu okna i po kliknięciu „Odśwież”.

## Klucze serwerów (dla właściciela bazy)

Właściciel bazy wydaje klucze na stronie `https://<adres-bazy>/admin` po zalogowaniu kluczem głównym `FRR_KEY`. Każdy klucz ma osobne dane: serwer widzi tylko swoich kierowców. Klucz można w każdej chwili wyłączyć. Klucz pokazuje się tylko raz, bo w bazie zapisany jest wyłącznie jego skrót.

## Bezpieczeństwo

Klucz `STORE_KEY` jest w konfiguracji serwera, którą CSP wysyła do każdego kierowcy. Osoba znająca się na rzeczy mogłaby go wyciągnąć i zmienić dane w bazie swojego serwera, ale nie innych serwerów. Na ligę wśród znajomych to wystarcza. Wszystkie kary trafiają na czat z prefiksem `FRR>`, więc admin je widzi. Właściciel głównego klucza nie powinien go używać na cudzych serwerach.

## Testy

```sh
./run_tests.sh
```

Testy logiki, symulacja całego weekendu na atrapie CSP i test bazy (Worker na atrapie D1).

## Licencja

© 2026 Maciej Szczepaniak. Wszelkie prawa zastrzeżone – patrz plik [LICENSE](LICENSE).

Każdy może za darmo używać skryptu na swoim serwerze, wczytując go z oficjalnego adresu na GitHubie. Bez pisemnej zgody autora nie wolno go przerabiać, publikować w innym miejscu, dołączać do innych modów ani sprzedawać.
