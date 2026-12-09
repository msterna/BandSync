# Specyfikacja projektu: BandSync (Prompter Sceniczny i Synchronizator Zespołu)

> Dokument odzwierciedla **aktualny stan wdrożenia** aplikacji (stan na grudzień 2026).

## 1. Platformy i fundamenty technologiczne
- **Platformy:** iOS, Android, macOS, Windows oraz **Web** (z jednej bazy kodu Flutter 3.x, Material 3, null-safe Dart).
- **Architektura:** feature-first (`lib/features/<nazwa>/data`, `domain`, `presentation`), logika biznesowa oderwana od UI.
- **Zarządzanie stanem:** `flutter_riverpod` 3.5 — wyłącznie `NotifierProvider` / `AsyncNotifierProvider` (bez `StateProvider`), odczyt stanu przez `AsyncValue.when(data:, loading:, error:)`.
- **Nawigacja:** `go_router` (route `/home`, `/song/<id>`, `/song/<id>/edit`, ekran sesji sieciowej).
- **Baza danych:** lokalny SQLite przez `drift` — **schemat w wersji 3** (`schemaVersion = 3`), z migracjami `addColumn`.
- **Wsparcie Web:** otwarcie bazy przez `open_connection_io.dart` / `open_connection_web.dart` z workerem WASM (`web/drift_worker.js` + `web/sqlite3.wasm`).
- **Praca offline-first:** pełne działanie bez internetu i chmury. Identyfikatorem piosenki jest `UUID` (dwie różne aranżacje mogą mieć ten sam tytuł).

## 2. Architektura folderów

```
app_projekt/
├── lib/
│   ├── core/
│   │   ├── constants/            # stałe aplikacji
│   │   ├── database/             # app_database.dart (schemat Drift v3), database_provider.dart,
│   │   │                         # open_connection_io.dart / open_connection_web.dart
│   │   ├── exceptions/
│   │   ├── services/
│   │   ├── theme/                # AppColorScheme, motywy sceniczne
│   │   └── utils/
│   ├── shared/                   # wspólne widgety i helpery
│   ├── features/
│   │   ├── songs/                # Śpiewnik: data (repozytorium, providery, modele SearchResults),
│   │   │                         # presentation (songbook_screen, letter_grid, alphabet_bar,
│   │   │                         # search_bar, song_tile)
│   │   ├── song_viewer/          # Widok piosenki: vocalist_slides_view, instrumentalist_view,
│   │   │                         # drummer_view, continuous_lyrics_view, musician_notes_view,
│   │   │                         # draggable_page_view, stage_edit_gate,
│   │   │                         # providery: font_size, metronome, live_follow
│   │   ├── song_editor/          # Edytor utworu (repozytorium, save_song_use_case)
│   │   ├── musician_profiles/    # Profile muzyków + notatki profilowe, profile_selection_screen,
│   │   │                         # home_screen (zwijany AppBar)
│   │   ├── network/              # Master/Klient: master_server_service, client_connection_service,
│   │   │                         # database_sync_service, network_token_store, network_message,
│   │   │                         # network_session_screen, sync_conflict_diff_screen
│   │   ├── settings/             # Ustawienia (motywy, blokada edycji, przełączniki widoku)
│   │   ├── search/               # (rezerwacja modułu wyszukiwania)
│   │   ├── backup/               # Kopia zapasowa / eksport bazy
│   │   └── import/               # Import .pptx/.ppsx (parser slajdów, wykrywanie duplikatów)
│   └── main.dart                 # ProviderScope, router, globalny listener Live
└── web/                          # drift_worker.js, sqlite3.wasm, index.html
```

## 3. Schemat bazy Drift (wersja schematu 3)

| Tabela | Kolumny |
|---|---|
| `songs` | `id` (UUID), `title`, `lyrics` (slajdy rozdzielone `---`), **`bpm` (nullable)**, **`timeSignature`**, `createdAt`, `updatedAt` |
| `alt_titles` | `songId` → `songs.id`, `altTitle` |
| `chord_sets` | `songId` → `songs.id`, `key` (tonacja), `capo` (próg kapodastra), `chords` (zapis akordów), `isDefault`, **`defaultProfileIds`** (lista ID profili, dla których zestaw jest domyślny) |
| `song_tags` | `songId` → `songs.id`, `tag` |
| `musician_profiles` | `profileId` (UUID), `role`, `name` |
| `musician_notes` | `songId` → `songs.id`, `profileId` → `musician_profiles.profileId`, `note` |

Migracje do v3 (`onUpgrade`): `addColumn(songs, songs.bpm)`, `addColumn(songs, songs.timeSignature)`, `addColumn(chordSets, chordSets.defaultProfileIds)`.

## 4. Profile muzyków (wielokrotni muzycy na jednym instrumencie)
- Przy pierwszym uruchomieniu (oraz w ustawieniach) użytkownik tworzy/wybiera **Profil Muzyka** (`MusicianProfile`):
  - **Kategoria roli:** `Wokalista`, `Instrumentalista` (Gitara, Gitara basowa, Perkusja/Perkusista, Skrzypce, Pianino, Klawisz) lub inne — każdy inny profil otrzymuje pełny układ instrumentalisty.
  - **Nazwa profilu (dowolna):** wielu muzyków na tym samym instrumencie, np. *„Gitara 1”*, *„Pianino”*, *„Wokal 1”*.
  - Każdy profil ma własne `profileId` — do notatek (`musician_notes`), przełączników widoku i domyślnych zestawów akordów (`chord_sets.defaultProfileIds`).

## 5. Nienegocjowalne zasady muzyczne
- **Brak automatycznej transpozycji:** każdy zestaw akordów zapisywany niezależnie przez użytkownika.
- **Wiele zestawów akordów (`chord_sets`):** dowolna liczba zestawów na piosenkę; w edytorze każdy zestaw można przypisać jako **domyślny dla wybranych profili** (wielokrotny wybór chipów profili → `defaultProfileIds`).
- **Zachowanie białych znaków:** w sekcji `chords` wszystkie spacje, wcięcia i przełamania linii zachowane co do znaku (wyłącznie czcionka `monospace`, zero normalizacji).
- **5 trybów rozmiaru czcionki:** `AUTO` (oblicza maksymalny rozmiar w 2D — szerokość i wysokość — na bieżąco, bez przewijania), `MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`. Wybór zapisywany i współdzielony między wszystkimi widokami.
- **Blokada wygaszania ekranu:** `wakelock_plus` aktywny w widoku piosenki.
- **Motywy kolorystyczne:** konfigurowalne palety (`AppColorScheme`). Domyślnie: złamana biel `#EDEDED` na głębokiej czerni `#0D0D0D`, akordy `#FFB74D`.
- **Globalna blokada edycji scenicznej:** przełącznik w Ustawieniach (`stageEditLockProvider`) blokuje otwieranie Edytora z widoku piosenki (LongPress) — komunikat „Edycja zablokowana w Ustawieniach”.

## 6. Widok piosenki — układ zależny od roli aktywnego profilu

### A. Wokalista — tryb slajdowy bez `AppBar`
- Otwiera **widok slajdowy tekstu** (po slajdzie, bez akordów, separator `---`), z pełnym nakładką **6 stref dotyku**:
  1. **Lewy górny róg (110×90):** skok na **1. slajd** bieżącej piosenki.
  2. **Prawy górny róg (110×90):** przełączenie **Czarnego Ekranu** (ponowne dotknięcie przywraca treść).
  3. **Dolny pasek (pełna szerokość, 72 px):** **powrót do Śpiewnika** (bezpieczne wyjście także gdy Master wymusił otwarcie utworu — fallback do `/home`).
  4. **Lewa połowa (pas środkowy):** poprzedni slajd.
  5. **Prawa połowa (pas środkowy):** następny slajd.
  6. **LongPress w pasie środkowym:** otwarcie **Edytora** utworu (chyba że włączona jest globalna blokada edycji).
- **Brak `AppBar`** — maksymalna powierzchnia slajdu; dyskretna półprzezroczysta ikonka rozmiaru czcionki na górze.
- Tryb `AUTO` skaluje tekst **w 2D w czasie rzeczywistym** (dopasowanie do szerokości i wysokości z rezerwą na licznik slajdów i dolny pasek).
- Licznik `Slajd X / Y` w prawym dolnym rogu; haptyka przy zmianach slajdów.

### B. Instrumentalista (Gitara, Bas, Pianino, Klawisz, Skrzypce…) — 3 przesuwane karty
- `PageView` (`DraggablePageView` — obsługa palca, myszy, trackpada i stylusa) z **startem na karcie środkowej** (`initialPage: 1`):
  **`Tekst ← Akordy → Notatki`**
  1. **Karta 1 – Tekst ciągły:** cały tekst utworu łącznie (slajdy łączone po usunięciu `---`).
  2. **Karta 2 (środkowa, domyślna) – Akordy:** wybrany zestaw tonacji w czcionce `monospace` z zachowaniem 100% białych znaków; pasek szybkiego przełączania zapisanych zestawów tonacji/capo.
  3. **Karta 3 – Notatki muzyka:** notatki aktywnego profilu (`songId` + `profileId`), z możliwością podejrzenia notatek innych profili.
- **Sceniczne notatki edytowane przez `LongPress`** na karcie notatek — arkusz edycji zapisywany przez `saveMusicianNoteProvider`.
- **Przełączniki widoczności per profil** (zapisywane indywidualnie): `Tonacja`, `Capo` oraz **dolny pasek zakładek** (`PageTabBar Tekst | Akordy | Notatki` — po jego ukryciu karty przełączane są wyłącznie przeciąganiem).
- Klinialne etykiety dolnego paska przerzucają bezpośrednio na daną kartę.

### C. Perkusista — 3 przesuwane karty z metronomem
- Ten sam układ 3 kart ze **startem na karcie środkowej**: **`Tekst ← Metronom → Notatki`**.
- **Karta Metronom (środkowa):** duży odczyt **BPM** i **metrum** (`songs.bpm`, `songs.timeSignature`), **lampka mrugająca w tempie BPM**, przełącznik włącz/wyłącz metronom (`metronomeProvider`).
- Karty Tekst i Notatki — jak u instrumentalisty; LongPress otwiera edytor (z blokadą).

## 7. Śpiewnik (HomeScreen)
- **Zwijany górny `AppBar`:** chowa się po dotknięciu ikony „oko” w rogu, a ponownie pokazuje przeciągnięciem w dół od górnej krawędzi — zwalnia placek na listę utworów.
- **Stały baner wyszukiwania** na górze listy; filtrowanie w locie podczas wpisywania.
- **Wyszukiwarka 2-stopniowa (Drift):**
  1. Najpierw sekcja **„Tytuły, tytuły alternatywne i tagi”** (`titleMatches` — z podtytułami `Tag: …` oraz `→ Tytuł główny` dla trafień w tytuł alternatywny).
  2. Poniżej sekcja **„Dopasowania w treści”** (`lyricsMatches`) — kafelki utworów wyświetlają **podgląd trafionej linijki tekstu** (pierwsza linijka zawierająca zapytanie, case-insensitive; `maxLines: 2`).
- **Szachownica liter** (`LetterGrid` — `GridView` dużych kafelków z aktywnymi literami) nad listą wyników.
- **Boczny pasek szybkiego przewijania** (`AlphabetBar`, prawa krawędź, pełna wysokość): skok do sekcji literowej; symbol **`#` zawsze przeskakuje do sekcji tagów** na dole listy.
- Sekcje: **Ostatnio otwierane** (10 ostatnich), grupy utworów według pierwszej litery, **sekcja tagów** na samym dole (dotknięcie tagu filtruje listę).

## 8. Sieć Wi-Fi: Master (serwer) + Klienci

### Master
- Urządzenie-Master uruchamia lokalny serwer **`shelf` + `shelf_web_socket`** i rozgłasza się w sieci przez **mDNS/Bonjour (`bonsoir`**, typ usługi `_bandsync._tcp`).
- Zabezpieczenie hasłem sesji; Klient podaje je tylko przy pierwszym połączeniu (token zapisywany lokalnie — `network_token_store`).
- Karta statusu Master: adresy, stan mDNS, liczba podłączonych klientów.

### Klient
- Tryby przy uruchomieniu: *Graj solo (Offline)*, *Uruchom jako Master*, *Podłącz do serwera (Klient)* — auto-wykrywanie po mDNS plus ręczne IP jako opcja awaryjna.
- **Historia zapisanych serwerów:** karta „saved servers” (`savedServersProvider`) — jedno dotknięcie łączy ponownie, ikona kosza usuwa pojedynczy wpis.

### Współpraca na żywo (Live)
- Komunikaty `live_song_changed` / `live_slide_changed`: wybór piosenki lub zmiana slajdu na Masterze otwiera/przesuwa utwór na wszystkich podłączonych klientach (każde urządzenie renderuje zgodnie ze swoją rolą).
- **Śledzenie Live z możliwość swobodnego powrotu do Śpiewnika:** globalny listener w `main.dart` routuje klienta do widoku utworu, ale dolna strefa dotyku / strzałka wstecz zawsze pozwala wrócić do `/home` — także gdy Master wymusił otwarcie utworu.

### Dwukierunkowa synchronizacja bazy SQLite
- `sync_request` / `sync_payload`: pełne paczki danych (`SyncSongBundle`) wymieniaane dwukierunkowo przy podłączeniu klienta.
- **Notatki** powiązane z `(songId, profileId)` — uwagi *„Gitara 1”* nie nadpisują *„Gitara 2”* ani *„Pianino”*; muzyk zachowuje swoje notatki na każdym urządzeniu.
- **Konflikty** (ten sam `UUID`, różne `updatedAt`): **ekran diff** (`sync_conflict_diff_screen`) z porównaniem obu wersji i wyborem wersji do zapisania.

## 9. Edytor utworu i Import/Eksport
- **Edytor (z ochroną przed utratą niezapisanych zmian):** tytuł główny, dynamiczna lista tytułów alternatywnych, tagi tematyczne, dynamiczna lista zestawów akordów (`Tonacja`, `Capo`, `Akordy`, **Domyślny zestaw dla profili** — multiselect `defaultProfileIds`), tekst piosenki (slajdy `---`) oraz notatki profilowe.
- **Importer PowerPointa (`.pptx` / `.ppsx`):** formularz z zakresem slajdów spisu treści, odczyt hiperłączy z XML (`archive` + `xml`), grupowanie tytułów do tego samego slajdu i interaktywny monit (`RadioButton`) wyboru tytułu głównego; grouping slajdów piosenki do pola `lyrics`; wykrywanie duplikatów (`song_duplicate_detector`).
- **Import / Eksport ZIP (`.txt` UTF-8 w formacie Funtownika):** składnia `TITLE:`, `ALT:`, `KEY:`, `CAPO:`, `CHORDS:`, `LYRICS:`, `NOTES:` z raportem i wykrywaniem duplikatów.
- **Import / Eksport `.json`:** pełna kopia zapasowa bazy (profile i notatki włącznie).

## 10. Kluczowe zależności (stan `pubspec.yaml`)
`flutter_riverpod ^3.5.0`, `go_router ^18.1.4`, `drift ^2.35.4` (+ `drift_dev`, `sqlite3_flutter_libs`, `sqlite3_wasm` dla Web), `bonsoir ^7.1.6`, `shelf ^1.4.3`, `shelf_web_socket ^3.0.0`, `web_socket_channel ^3.0.3`, `wakelock_plus ^1.8.2`, `file_picker`, `archive`, `xml`, `uuid`, `freezed`, `shared_preferences`.