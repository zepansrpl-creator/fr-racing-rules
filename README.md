# FR Racing Rules

Skrypt online CSP dla serwerów Assetto Corsa (ACSM, w tym Race Weekend) z zasadami weekendu wyścigowego:

| Zasada | Jak działa |
|---|---|
| **Parc fermé** | Wyścig zaczyna się na komplecie opon, na którym kierowca zrobił najlepszy czas w kwalifikacjach. Zużycie jest takie, jakie miały te opony, gdy kierowca ostatni raz wrócił na nich do boksu. Mieszanka musi być ta sama. Kierowca bez czasu w kwalifikacjach dostaje nowe opony bez kary. |
| **Blokada setupu** | W wyścigu obowiązuje setup z najlepszego okrążenia w kwalifikacjach. Wolno zmienić tylko paliwo, ciśnienie w oponach i balans hamulców (do ustawienia). Kierowca z innym setupem widzi przed startem ostrzeżenie i może wrócić do właściwego. Jeśli tego nie zrobi, w chwili startu zostaje przeniesiony do alei i startuje z pit lane. |
| **Limit kompletów opon** | Limit łączny albo na mieszanki, liczony na cały weekend albo na każdą sesję. Po wyczerpaniu limitu skrypt sam zakłada najmniej zużyty używany komplet tej mieszanki, a kierowca może wybrać inny. Używany komplet ma takie zużycie, jak przy ostatnim zjeździe do boksu. |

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
SCRIPT = "https://raw.githubusercontent.com/zepansrpl-creator/fr-racing-rules/v0.3.0/fr_racing_rules.lua"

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
| `WET_COMPOUNDS` | `W,WET*,RAIN*,INTER*` | nazwy mieszanek deszczowych (jak w grze); `*` na końcu = wszystkie zaczynające się tak |
| `WET_FREE` | `1` | `1` = deszczowe poza limitem kompletów, a gdy pada – bez parc fermé i bez kary za zmianę mieszanki; `0` = deszczowe jak każde inne |
| `CHAT_PREFIX` | `FRR>` | początek wpisów skryptu na czacie |

Nazwy pozycji setupu (np. `CAMBER_LF`, `ARB_FRONT`) są takie jak w pliku setupu auta. Lista jest widoczna w oknie skryptu testowego.

## Jak liczone są komplety

- Każde nowe opony liczą się jako komplet: opony na początku treningu i kwalifikacji oraz każda wymiana opon w boksie.
- Komplet, który nie wyjechał na tor (0 km), wraca do puli, gdy kierowca założy inny. Na przykład gra daje nowe opony na starcie kwalifikacji, a kierowca od razu wybiera używany komplet: nowy nie zostaje policzony.
- Wyścig zaczyna się na komplecie z kwalifikacji (parc fermé), więc nie jest to nowy komplet.
- Kierowca bez czasu w kwalifikacjach zaczyna wyścig na nowych oponach. Liczą się one do puli, ale nie są blokowane.
- Założenie używanego kompletu nie zużywa limitu.
- Opony deszczowe (`WET_COMPOUNDS`) nie liczą się do limitu (`WET_FREE = 1`).
- Gdy kierowca rozłączy się i wróci do tej samej sesji, skrypt zakłada mu z powrotem ten sam komplet z tym samym przebiegiem i nie liczy nowego.

## Wybór kompletu

Kierowca może wybrać komplet na trzy sposoby:

1. **Panel w boksie.** Gdy auto stoi w boksie (także w menu setupu), w prawym górnym rogu widać panel „Twoje komplety opon”. Kafelki pokazują, ile nowych kompletów zostało. Przy każdym komplecie widać, ile opony zostało (%) na każdym kole (LP, PP, LT, PT), przebieg, sesję i flatspoty. Przycisk „Załóż” zakłada komplet od razu. Komplet z najlepszego okrążenia kwalifikacji ma oznaczenie „★ na wyścig”.
2. **Klawisze `[` i `]`.** Stojąc w boksie, przełączają założony komplet. W czasie jazdy wybierają komplet na następny pitstop. Klawisze można przypisać do przycisków kierownicy w ustawieniach sterowania CSP albo w oknie „FR Racing Rules”.
3. **Automatycznie.** Po wyczerpaniu limitu nowych skrypt sam zakłada najmniej zużyty komplet tej mieszanki. Na pitstopie bez wyboru kierowcy: nowy komplet, gdy wolno, inaczej najmniej zużyty.

**Pitstop w wyścigu.** Na torze, po wciśnięciu `[` albo `]` (i zawsze w alei), widać pasek „Komplet na następny pitstop”. Mieszankę nadal ustawia menu pitstopu gry. Jeśli wybrany komplet ma inną mieszankę niż ta w menu pitstopu, kierowca widzi ostrzeżenie jeszcze na torze.

## Przywracanie setupu z kwalifikacji

- Przy najlepszym okrążeniu w kwalifikacjach skrypt zapamiętuje cały setup w bazie. Jeśli kierowca ma w setupie niezapisane zmiany, dostaje przypomnienie, żeby zapisał setup też w grze.
- W wyścigu przy innym setupie na ekranie i w oknie „FR Racing Rules” jest tabela „masz teraz → ustaw” z wartościami jak w menu gry.
- Przycisk „Zapisz setup z kwalifikacji jako plik” próbuje zapisać plik `FRR_<weekend>.ini` w folderze setupów auta i toru. Wtedy wystarczy go wczytać w menu setupu. Jeśli CSP nie pozwoli zapisać pliku, jest „Kopiuj setup do schowka”, a wartości można też ustawić ręcznie z tabeli.
- Na serwerze ze stałym setupem (fixed setup) blokada setupu sama się wyłącza.

## Deszcz

Przy `WET_FREE = 1`, gdy pada, kierowca może przed wyścigiem założyć opony deszczowe. Wtedy nie ma parc fermé ani kary za inną mieszankę niż w kwalifikacjach (reszta setupu nadal jest zablokowana). Jeśli najlepsze okrążenie w kwalifikacjach było na deszczowych, wyścig zaczyna się bez parc fermé, a kierowca wybiera mieszankę dowolnie. Na suchym torze start na deszczowych to zła mieszanka, czyli start z alei.

## Okna

- **FR Racing Rules** (każdy kierowca): weekend, stan bazy, najlepszy czas z kwalifikacji, stan setupu i tabela do jego przywrócenia, zapis i kopiowanie setupu, komplety z % zostało na kołach i przyciskiem „Załóż”, wybór na pitstop, klawisze oraz wygląd. W „Wyglądzie” są: panel w boksie (wł./wył.), zwykłe kolory dla potrójnych monitorów i VR, położenie i wielkość komunikatów. Ustawienia zapisują się na komputerze kierowcy.
- **FR Racing Rules – admin**: wszyscy kierowcy z bazy (najlepszy czas, opony do parc fermé, liczba kompletów, setup: zgodny / inny / start z alei) i lista startujących z alei z przyciskiem „Kopiuj listę do schowka”. Lista odświeża się przy otwarciu okna i po kliknięciu „Odśwież”.

## Klucze serwerów (dla właściciela bazy)

Właściciel bazy wydaje klucze na stronie `https://<adres-bazy>/admin` po zalogowaniu kluczem głównym `FRR_KEY`. Każdy klucz ma osobne dane: serwer widzi tylko swoich kierowców. Klucz można w każdej chwili wyłączyć. Klucz pokazuje się tylko raz, bo w bazie zapisany jest wyłącznie jego skrót.

## Bezpieczeństwo

Klucz `STORE_KEY` jest w konfiguracji serwera, którą CSP wysyła do każdego kierowcy. Osoba znająca się na rzeczy mogłaby go wyciągnąć i zmienić dane w bazie swojego serwera, ale nie innych serwerów. Na ligę wśród znajomych to wystarcza. Wszystkie kary trafiają na czat z prefiksem `FRR>`, więc admin je widzi. Właściciel głównego klucza nie powinien go używać na cudzych serwerach.

## Testy

```sh
./run_tests.sh
```

Testy logiki, symulacja całego weekendu na atrapie CSP (w tym rozłączenie, deszcz, panel w boksie, klawisze i pitstop) i test bazy (Worker na atrapie D1).

## Licencja

© 2026 Maciej Szczepaniak. Wszelkie prawa zastrzeżone – patrz plik [LICENSE](LICENSE).

Każdy może za darmo używać skryptu na swoim serwerze, wczytując go z oficjalnego adresu na GitHubie. Bez pisemnej zgody autora nie wolno go przerabiać, publikować w innym miejscu, dołączać do innych modów ani sprzedawać.
