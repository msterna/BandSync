# Specyfikacja projektu: BandSync / Funtownik Pro (Prompter Sceniczny i Synchronizator Zespołu)

## 1. Platformy i fundamenty technologiczne
- **Platformy:** iOS, Android, macOS, Windows (z jednej bazy kodu Flutter).
- **Architektura:** Feature-first (`lib/features/<nazwa>/data`, `domain`, `presentation`), zarządzanie stanem: `flutter_riverpod`, nawigacja: `go_router`, lokalna baza SQLite: `drift`.
- **Praca offline-first:** Pełne działanie bez internetu i chmury. Identyfikatorem piosenki jest `UUID` (dwie różne aranżacje mogą mieć ten sam tytuł).

## 2. Profile muzyków (wielokrotni muzycy na jednym instrumencie)
- Przy pierwszym uruchomieniu (oraz w ustawieniach) użytkownik tworzy/wybiera swój **Profil Muzyka** (`MusicianProfile`):
  - **Kategoria roli:** `Wokalista` lub `Instrumentalista` (np. Gitara, Gitara basowa, Perkusja, Skrzypce, Pianino, Klawisz).
  - **Nazwa profilu (dowolna):** pozwala na wielu muzyków na tym samym instrumencie, np. *„Gitara 1”*, *„Gitara 2”*, *„Pianino”*, *„Klawisz”*, *„Wokal 1”*.
  - Każdy profil ma swoje `profileId`, co pozwala przypisywać indywidualne notatki i domyślne zestawy akordów.

## 3. Nienegocjowalne zasady muzyczne (z projektu Funtownik)
- **Brak automatycznej transpozycji:** Każdy zestaw akordów jest zapisywany niezależnie przez użytkownika.
- **Wiele zestawów akordów (`chord_sets`):** Piosenka może mieć dowolną liczbę zestawów akordów (`key` – tonacja, `capo` – próg kapodastra, `chords` – zapis akordów, `isDefault`).
- **Zachowanie białych znaków:** W sekcji `chords` wszystkie spacje, podwójne spacje, wcięcia i przełamania linii muszą być zachowane co do znaku (wyłącznie czcionka `monospace`, zero normalizacji).
- **5 trybów rozmiaru czcionki:** `AUTO` (obliczający maksymalny rozmiar czcionki na podstawie najdłuższej linii i dostępnej wysokości ekranu bez zbędnego przewijania), `MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`.
- **Blokada wygaszania ekranu:** Aktywna podczas pracy aplikacji (`wakelock_plus`).
- **System motywów kolorystycznych:** Konfigurowalne palety (`AppColorScheme`: tło, tekst główny, akordy, akcenty) z możliwością definiowania własnych zestawów w ustawieniach. Domyślnie: złamana biel (`#EDEDED`) na głębokiej czerni (`#0D0D0D`), akordy w kolorze `#FFB74D`.

## 4. Widok piosenki (Różny układ dla Wokalisty i Instrumentalisty)
### A. Widok dla Wokalisty (Tryb Slajdowy + Strefy Dotyku)
- Otwiera od razu **widok slajdowy tekstu** (bez akordów, podzielony na klasyczne slajdy jak w PowerPoint, separator `---`).
- **Strefy dotyku (Tap Zones) na całym ekranie:**
  - *Prawa połowa ekranu (Tap):* Następny slajd.
  - *Lewa połowa ekranu (Tap):* Poprzedni slajd.
  - *Górny lewy róg (Tap):* Powrót na **1. slajd bieżącej piosenki** (szybka powtórka).
  - *Górny prawy róg (Tap):* Przełączenie **Czarnego Ekranu** (wygaszenie treści między utworami; ponowne dotknięcie przywraca treść).
  - *Dolna krawędź:* Powrót do **Spisu treści**.
  - *Środek ekranu (LongPress):* Otwarcie **Edytora** utworu.

### B. Widok dla Instrumentalisty (Gitara 1, Gitara 2, Pianino, Klawisz itd. – 3 karty przesuwane palcem)
Przejście między kartami gestem przeciągnięcia palcem w bok (`PageView`):
1. **Karta 1 (Domyślna) – Akordy:** Tytuł, `Capo: X`, akordy w czcionce monospace oraz pasek szybkiego przełączania zapisanych zestawów tonacji/capo na dole ekranu.
2. **Karta 2 (Przeciągnięcie palcem w bok) – Tekst ciągły:** Wyświetla **cały tekst piosenki w formie ciągłej** (automatycznie połączony ze slajdów po usunięciu separatorów `---`), umożliwiając wygodne czytanie całego utworu bez klikania slajdów.
3. **Karta 3 (Kolejne przeciągnięcie) – Notatki muzyka:** Wyświetla notatki przypisane do aktywnego profilu muzyka (np. *Gitara 1*) z opcją podejrzenia notatek innych profili w zespole.
- *Dłuższe przytrzymanie palca (`LongPress`) na ekranie otwiera Edytor utworu.*

### C. Widok dla perkusisty:
1. **Karta 1 (Domyślna) - Metrum i BPM oraz lampka mrugająca z prędkością BPM oraz przełącznik włącz wyłącz metronom.
2. **Karta 2 (Przeciągnięcie palcem w bok) – Tekst ciągły:** Wyświetla **cały tekst piosenki w formie ciągłej** (automatycznie połączony ze slajdów po usunięciu separatorów `---`), umożliwiając wygodne czytanie całego utworu bez klikania slajdów.
3. **Karta 3 (Kolejne przeciągnięcie) – Notatki muzyka:** Wyświetla notatki przypisane do aktywnego profilu muzyka z opcją podejrzenia notatek innych profili w zespole.
- *Dłuższe przytrzymanie palca (`LongPress`) na ekranie otwiera Edytor utworu.*

## 5. Sieć Wi-Fi: Tablet Master jako serwer + Telefony Klienci
- **Wbudowany serwer w aplikacji:** Urządzenie uruchomione jako **Master** (np. tablet lidera) uruchamia lokalny serwer WebSocket i rozgłasza się w sieci Wi-Fi routera przez mDNS/Bonjour (`bonsoir`).
- **Zabezpieczenie hasłem:** Master ustawia hasło sesji. Klient podaje je tylko przy **pierwszym połączeniu** (token zapisuje się lokalnie).
- **Tryby przy uruchomieniu:** *Graj solo (Offline)*, *Uruchom jako Master*, *Podłącz do serwera (Klient)* (auto-wykrywanie po mDNS + ręczne IP jako opcja awaryjna).
- **Współpraca na żywo (Live):** Wybór piosenki lub zmiana slajdu na tablecie Master automatycznie otwiera ten utwór/slajd na wszystkich podłączonych telefonach Klientów (każdy wyświetla widok zgodny ze swoją kategorią roli).
- **Pełna synchronizacja bazy SQL (w tym notatek profilowych):**
  - Dwukierunkowe scalanie bazy przy podłączaniu klientów w kolejności połączeń.
  - **Synchronizacja notatek:** Notatki w tabeli `musician_notes` są powiązane z `(songId, profileId)` i są w pełni synchronizowane między urządzeniami – uwagi wpisane dla *„Gitara 1”* nie nadpisują uwag *„Gitara 2”* czy *„Pianino”*, a po przesiadce na inne urządzenie muzyk zachowuje swoje notatki.
  - **Konflikty:** W razie konfliktu edycji tego samego utworu (`UUID` + różne `updatedAt`) – ekran porównania obu wersji (diff) i wybór wersji do zapisania.

## 6. Śpiewnik, Tagi, Ostatnio otwierane i Wyszukiwarka 2-stopniowa
- **Dynamiczny spis treści:** Generowany z SQL na podstawie tytułu głównego oraz wszystkich tytułów alternatywnych (każdy tytuł alternatywny to osobny wpis pod swoją pierwszą literą).
- **Szachownica liter + baner boczny:** Siatka kafelków z aktywnymi literami alfabetu, a na liście tytułów – pionowy pasek szybkiego przewijania po prawej krawędzi ekranu.
- **Filtry:** Sekcja **Ostatnio otwierane** oraz filtrowanie po **Tagach tematycznych** (np. *Do Ducha, O krzyżu, Psalm*).
- **Wyszukiwarka 2-stopniowa:** Wyniki pogrupowane najpierw według **dopasowań w tytułach i tagach**, a poniżej według **dopasowań w treści piosenek**.

## 7. Edytor utworu i Import/Eksport (`.pptx`, `.zip`/`.txt`, `.json`)
- **Edytor (z ochroną przed utratą niezapisanych zmian):** Tytuł główny, dynamiczna lista tytułów alternatywnych („+ Dodaj tytuł”), tagi tematyczne, dynamiczna lista zestawów akordów (`Tonacja`, `Capo`, `Akordy`, `Domyślny`), tekst piosenki (slajdy rozdzielone `---`) oraz notatki dla wybranego profilu muzyka.
- **Importer 1200-slajdowego PowerPointa (`.pptx` / `.ppsx`):**
  - Formularz z zakresem: **Slajdy spisu treści: od [X] do [Y]** (domyślnie pomija slajd 1 – czarny ekran i slajd 2 – kratownicę liter).
  - Odczyt hiperłączy z XML (`archive` + `xml`), grupowanie tytułów wskazujących na ten sam slajd docelowy oraz **interaktywny monit przed zapisem (`RadioButton`)**, w którym użytkownik wybiera, który tytuł z grupy jest **Tytułem głównym**, a reszta staje się **Tytułami alternatywnymi**.
  - Grupowanie slajdów piosenki do pola `lyrics` (rozdzielonych `---`).
- **Import / Eksport ZIP (`.txt` UTF-8 w formacie Funtownika):** Obsługa składni `TITLE:`, `ALT:`, `KEY:`, `CAPO:`, `CHORDS:`, `LYRICS:`, `NOTES:` z raportem i wykrywaniem duplikatów.
- **Import / Eksport `.json`:** Pełna kopia zapasowa bazy (wraz z profilami i notatkami).

## 8. Zadanie startowe dla Ciebie (Agent AI)
1. Sprawdź w `context7` aktualne wersje paczek: `drift`, `sqlite3_flutter_libs`, `flutter_riverpod`, `go_router`, `wakelock_plus`, `file_picker`, `archive`, `xml`, `bonsoir`, `shelf`, `shelf_web_socket`, `web_socket_channel`, `uuid`.
2. Zaprojektuj architekturę folderów, schemat bazy Drift (`songs`, `alt_titles`, `chord_sets`, `song_tags`, `musician_profiles`, `musician_notes`) oraz kolejność wdrażania modułów. Po mojej akceptacji rozpocznij budowę od fundamentów bazy danych, profili muzyków, systemu motywów oraz ekranów Śpiewnika i Edytora.
