# Zmiany

## 0.3.0

### Nowe funkcje
- Panel kompletów w boksie: ile opony zostało na każdym kole, flatspoty, „Załóż”.
- Klawisze `[` i `]` do wyboru kompletu, do przypisania na kierownicę.
- Wybór kompletu na następny pitstop i ostrzeżenie, gdy menu pitstopu ma inną mieszankę.
- Po wyczerpaniu limitu skrypt sam zakłada najmniej zużyty komplet.
- Tabela „masz teraz → ustaw”, zapis setupu z kwalifikacji do pliku i do schowka.
- Przypomnienie o niezapisanym setupie przy najlepszym okrążeniu w kwalifikacjach.
- Opony deszczowe poza limitem, a gdy pada – bez parc fermé i kary za mieszankę.
- Oznaczenie „★ na wyścig” przy komplecie z najlepszego okrążenia.
- Panel admina: stan setupu kierowców i lista startujących z alei do skopiowania.
- Położenie, wielkość i zwykłe kolory komunikatów (potrójne monitory, VR).

### Poprawki
- Po rozłączeniu i powrocie kierowca dostaje ten sam komplet, a nowy nie jest liczony.
- Komplet, który nie wyjechał na tor, wraca do puli.
- Gdy gra zaraz po ustawieniu opon da nowe, skrypt ustawia przebieg jeszcze raz.
- Na serwerze ze stałym setupem blokada setupu się wyłącza.

## 0.2.0

### Nowe funkcje
- Wspólna baza autora ustawiona domyślnie – inny serwer wpisuje tylko swój klucz (`STORE_KEY`).
- Klucze serwerów: każdy serwer ma osobne dane; strona `/admin` bazy do wydawania i wyłączania kluczy.
- Baza przeniesiona na D1 (wyższe darmowe limity zapisów); nadal można postawić własną.
- Komunikat o złym kluczu bazy w oknie kierowcy.

### Poprawki
- Panel admina odświeża listę kierowców tylko przy otwarciu i po kliknięciu „Odśwież” (wcześniej co 30 s, co zużywało limit bazy).

## 0.1.0

### Nowe funkcje
- Parc fermé: start wyścigu na komplecie z najlepszego okrążenia w kwalifikacjach, ze zużyciem z ostatniego powrotu do boksu i na tej samej mieszance.
- Blokada setupu z kwalifikacji (wolne: paliwo, ciśnienie, balans hamulców); ostrzeżenie przed startem, a bez poprawy start z alei.
- Limit kompletów opon: łączny lub na mieszanki, na weekend lub na sesję; ponad limit wybór używanego kompletu w oknie skryptu.
- Baza danych na Cloudflare, dzięki której zasady działają mimo restartu serwera między sesjami.
- Okno kierowcy i panel admina, PL/EN.
