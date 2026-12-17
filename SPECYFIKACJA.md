# Specyfikacja projektu: BandSync (Prompter Sceniczny i Synchronizator Zespołu)

> Dokument odzwierciedla **aktualny stan wdrożenia** aplikacji (stan na 14.12.2026).

**Stan weryfikacji (audyt kodu):** `flutter analyze` — **0 uwag**; `flutter test` — **64/64 testów przechodzi**.

## 1. Platformy i fundamenty technologiczne
- **Platformy:** iOS, Android, macOS, Windows oraz **Web** (z jednej bazy kodu Flutter 3.x, Material 3, null-safe Dart).
- **Architektura:** feature-first (`lib/features/<nazwa>/data`, `domain`, `presentation`), logika biznesowa oderwana od UI.
- **Zarządzanie stanem:** `flutter_riverpod` 3.5 — wyłącznie `NotifierProvider` / `AsyncNotifierProvider` (bez `StateProvider`), odczyt stanu przez `AsyncValue.when(data:, loading:, error:)`.
- **Nawigacja:** `go_router` (route `/home`, `/song/<id>`, `/song/<id>/edit`, ekran sesji sieciowej).
- **Baza danych:** lokalny SQLite przez `drift` — **schemat w wersji 3** (`schemaVersion = 3`), z migracjami `addColumn`.
- **Wsparcie Web:** otwarcie bazy przez `open_connection_io.dart` / `open_connection_web.dart` z workerem WASM (`web/drift_worker.js` + `web/sqlite3.wasm`).
- **Praca offline-first:** pełne działanie bez internetu i chmury. Identyfikatorem piosenki jest `UUID` (dwie różne aranżacje mogą mieć ten sam tytuł).
- **Konfiguracja Androida (Krok 4C-1):**
  - Nazwa aplikacji **`BandSync`** (`android:label` w `AndroidManifest.xml`); identyfikator pakietu **`io.github.msterna.bandsync`** (`namespace` i `applicationId` w `android/app/build.gradle.kts`, `MainActivity` w pakiecie `io.github.msterna.bandsync`); ten sam Bundle ID na iOS i macOS.
  - Uprawnienia (w manifeście `main`, nie tylko `debug`): `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE` (wymagane przez `bonsoir`/mDNS), `NEARBY_WIFI_DEVICES` z flagą `android:usesPermissionFlags="neverForLocation"` (Android 13+ / API 33+ — skany Wi-Fi w bliskim zasięgu **bez wymuszania GPS**) oraz `WAKE_LOCK` (`wakelock_plus` — ekran włączony na scenie).
  - Otwieranie i import plików (`.pptx`, `.ppsx`, `.zip`, `.json`) przez `file_picker` na **SAF** (`ACTION_OPEN_DOCUMENT` / `ACTION_CREATE_DOCUMENT`) — **bez legacy `READ/WRITE_EXTERNAL_STORAGE`** na Androidzie 10–15; w manifeście tylko `<queries>` dla obsługiwanych typów MIME (package visibility Android 11+).
  - **Tryb poziomy i wycięcie kamery:** `android:windowLayoutInDisplayCutoutMode=shortEdges` w `res/values/styles.xml` i `res/values-night/styles.xml` — aplikacja renderuje się pod wycięcie (analogicznie do Dynamic Island na iOS), a `SafeArea` konsumuje wynikające wcięcia. Kolory pasków systemowych (`statusBarColor` / `navigationBarColor`) to `#0D0D0D` — spójne z ciemnym motywem scenicznym.
  - **Ochrona przed dolnym paskiem nawigacji (3 przyciski / gesty, edge-to-edge na Android 15+):** stałe dolne elementy każdego ekranu zostają powyżej `MediaQuery.viewPaddingOf(context).bottom` — dolny pasek zakładek `PageTabBar` (role sceniczne w `SafeArea`), boczny pasek liter w Śpiewniku (lista przewijana pełnym ekranem, pasek unosi się o wcięcie), przyciski akcji (Import w `SafeArea`, „Zapisz" w `AppBar` edytora). Wyjątek celowy: Wokal — siatka stref dotyku pokrywa cały ekran. Zweryfikowane testem widgetowym `test/android_navigation_bar_test.dart` (symulacja Androida 412×915 z paskiem 48 px: wszystkie elementy `y ≤ 867`).
  - Ikony: **adaptacyjne** (API 26+) generowane przez `flutter_launcher_icons` z tego samego `assets/icon/app_icon.png` dla `adaptive_icon_background` i `adaptive_icon_foreground` + legacy `mipmap-*/ic_launcher.png` dla starszych API; `android:icon="@mipmap/ic_launcher"`.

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
  - **Kategoria roli:** `Gitara`, `Instrument`, `Perkusja`, `Realizator`, `Skrzypce`, `Wokal` (układ alfabetyczny) — lista ról do wyboru pochodzi z katalogu `MusicianRole.all`; każdy inny (dowolny) zapisany profil otrzymuje pełny układ instrumentalisty. **Kompatybilność wsteczna:** starsze bazy i payloady sieciowe mogą zawierać poprzednie nazwy („Gitarzysta”, „Instrumentalista”, „Perkusista”, „Wokalista”) — wszystkie predykaty rozpoznawania ról akceptują obie formy, a helper `MusicianRole.displayName` normalizuje nazwę do bieżącego słownika (bez migracji bazy).
  - **Nazwa profilu (dowolna):** wielu muzyków na tym samym instrumencie, np. *„Gitara 1”*, *„Pianino”*, *„Wokal 1”*.
  - Każdy profil ma własne `profileId` — do notatek (`musician_notes`), przełączników widoku i domyślnych zestawów akordów (`chord_sets.defaultProfileIds`).

## 5. Nienegocjowalne zasady muzyczne
- **Brak automatycznej transpozycji:** każdy zestaw akordów zapisywany niezależnie przez użytkownika; widok piosenki pokazuje **zawsze oryginalną tonację i akordy** z bazy. Sceniczna transpozycja półtonowa (−12..+12, sekcja B) to wyłącznie **informacyjne ustawienie wartości instrumentu** (analogicznie do Capo dla gitarzysty) — nie przelicza niczego w aplikacji i nigdy nie modyfikuje zapisanego zestawu.
- **Wiele zestawów akordów (`chord_sets`):** dowolna liczba zestawów na piosenkę; w edytorze każdy zestaw można przypisać jako **domyślny dla wybranych profili** (wielokrotny wybór chipów profili → `defaultProfileIds`).
- **Zachowanie białych znaków:** w sekcji `chords` wszystkie spacje, wcięcia i przełamania linii zachowane co do znaku w zapisie i w edytorze (wyłącznie czcionka `monospace`, zero normalizacji w danych). Wyjątek wyświetlania: ewentualne tabulatory w tekście akordów karta renderuje jako pojedyncze spacje — `TextPainter` (pomiar AUTO) i iOS CoreText (render) używają różnych pozycji tabulatorów, a rozbieżność pomiar/render mogłaby wypchnąć dopasowany wiersz poza margines.
- **5 trybów rozmiaru czcionki:** `AUTO` (oblicza maksymalny rozmiar w 2D — szerokość i wysokość — na bieżąco, bez przewijania; dla bardzo długich utworów obowiązuje minimum: **14.0 px tekst ciągły** — tekst pozostaje przewijalny, **6.0 px akordy monospace** — dolny próg akordów jest tak niski, że nawet bardzo długi (80–90 znaków) wiersz akordów zmieści się w pełnej bezpiecznej szerokości ekranu i karta akordów w trybie `AUTO` **nigdy nie przewija się poziomo** (przewijanie pozostaje wyłącznie siatką bezpieczeństwa dla trybów ręcznych i tekstu ciągłego poniżej 14 px. W trybie `AUTO` dopasowany wiersz **nigdy nie wychodzi poza poziome marginesy karty** — z marginesami mieści się w 100% na ekranie w pionie i poziomie, szczegóły w sekcji 6 „Bezpieczne marginesy"), `MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`. Wybór zapisywany i współdzielony między wszystkimi widokami.
- **Blokada wygaszania ekranu:** `wakelock_plus` aktywny w widoku piosenki.
- **Motywy kolorystyczne:** konfigurowalne palety (`AppColorScheme`). Domyślnie: złamana biel `#EDEDED` na głębokiej czerni `#0D0D0D`, akordy `#FFB74D`.
- **Globalna blokada edycji scenicznej:** przełącznik w Ustawieniach (`stageEditLockProvider`) blokuje otwieranie Edytora z widoku piosenki (LongPress) — komunikat „Edycja zablokowana w Ustawieniach”.

## 6. Widok piosenki — układ zależny od roli aktywnego profilu

**Przełączniki widoczności widoku piosenki per profil** — każdą z flag `Tonacja`, `Capo`, `Transpozycja` oraz **dolny pasek zakładek** zapisuje się w `SharedPreferences` oddzielnie dla każdego `profileId` (klucz `profile_<nazwa>_<profileId>`, wartości domyślne włączone). Ekran Ustawień wyświetla wyłącznie przełączniki dotyczące roli aktywnego profilu (katalog `viewSettingsForRole`):

| Rola | Przełączniki widoku |
| --- | --- |
| `Gitara` | `Tonacja`, `Capo`, dolny pasek zakładek |
| `Instrument` (i inne role instrumentalne) | `Tonacja`, `Transpozycja`, dolny pasek zakładek |
| `Perkusja` | dolny pasek zakładek |
| `Realizator` | dolny pasek zakładek |
| `Skrzypce` | `Tonacja`, dolny pasek zakładek |
| `Wokal` | brak |

`Transpozycja` steruje widocznością scenicznej **kontrolki transpozycji (−12..+12)** w karcie Akordy układu `InstrumentalistView` (domyślnie włączona); w układzie `GuitaristView` kontrolka **nigdy się nie pojawia** — widok gitarzysty pokazuje wyłącznie `Tonację` oraz `Capo`. Wartość jest **informacyjna** — mówi muzykowi, jaką wartość Transpose ustawić w swoim instrumencie; szczegóły w sekcji B poniżej.

**Bezpieczne marginesy (SafeArea) — orientacja pozioma / Dynamic Island:** w trybie poziomym (Landscape Left/Right) na iPhone z Dynamic Island / wycięciem ekranu wcięcie boczne jest **asymetryczne** (~59 px po stronie wyspy, ~20 px po przeciwnej, plus dolny pasek home-indikatora). Cała zawartość widoków scenicznych — tekst, akordy, nagłówki `Tonacja` / `Capo` / `Transpozycja`, przyciski kontrolki transpozycji oraz **dolny pasek zakładek `PageTabBar`** — jest obejmowana przez `SafeArea` (margines lewy i prawy oraz dolny), tak aby w Landscape Left i Landscape Right nic nie wchodziło pod wyspę niezależnie od jej strony (układ ról niepianistycznych: `Scaffold` → `SafeArea` → karty). Obliczanie rozmiaru czcionki **AUTO** (`LyricsText`, karta tytułu układu `ViolinistView` oraz karta notatek układu `SoundEngineerView`) odbywa się **wewnątrz** `SafeArea` — mierzy dostępną szerokość i wysokość **po odjęciu** wcięć lewego/prawego; w razie osi nieskończonej fallbackiem jest **obszar bezpieczny** ekranu, nigdy pełny `MediaQuery.size` sprzed `SafeArea`.

**Reguła dopasowania AUTO (każda ścieżka obliczeń):** maksymalna szerokość wiersza = `min(szerokość skończonego constraintu, szerokość obszaru bezpiecznego)` **po odjęciu** (a) poziomych wcięć systemowych z `MediaQuery.padding` (Dynamic Island / wycięcie — w pionie iPhone'a 0 px, w poziomie ~59+20 px), (b) wszystkich poziomych marginesów widgetów/kart (`LyricsText.padding`: 16 px akordy, 20 px tekst ciągły, 24 px wokal; 24 px padding karta tytułu Skrzypiec) oraz (c) **2 px zapasu** na zaokrąglenia subpikselowe i rendering CoreText na iOS. Dzięki temu dopasowany tekst z **oboma** marginesami mieści się w 100% na ekranie (np. iPhone 393 px w pionie: akordy w przedziale `[16, 377]` px), a poziomy `SingleChildScrollView` ma przy dopasowanym tekście **zerowy zakres przewijania** — marginesy nie da się przesuwać poza krawędź ekranu (przewija tylko treści naprawdę niedopasowane: tryby ręczne — w trybie `AUTO` dzięki 6 px progowi dolnemu akordów nawet bardzo długie linie akordów się mieszczą; tekst ciągły może przewijać się poniżej 14 px). Pomiar `TextPainter` musi używać **identycznego stylu co render** (sztywne `letterSpacing: 0.0` i `fontWeight`; karta akordów: czcionka monospace — Menlo — z normalizacją tabulatorów `\t → ' '`) — bez tego `Text` (domyślnie `inherit: true`) scala styl z `DefaultTextStyle` dopiero w czasie renderowania i np. 0,25 px letterSpacing na glyph z motywu Material 3 poszerza dopasowany wiersz o szerokość marginesów (błąd wychwycony testem `chords_auto_fit_test.dart` — wąski ekran 393×852 w pionie). Wyjątek: **Wokal** — proporcjonalna siatka 5 stref dotyku pokrywa cały ekran (pełna powierzchnia, bez `SafeArea`), a treść slajdu, licznik slajdów i ikonka czcionki mają własne `SafeArea`.

### A. Wokal — tryb slajdowy bez `AppBar`
- Otwiera **widok slajdowy tekstu** (po slajdzie, bez akordów, separator `---`), z pełną nakładką **proporcjonalnej siatki 5 stref dotyku** `1/4 | 1/2 | 1/4` (pas górny i dolny po ćwierci ekranu, pas środkowy — połowa; siatka skaluje się z rozmiarem okna):
  1. **Pas górny (1/4), lewa połowa:** **powrót do Śpiewnika** (bezpieczne wyjście także gdy Master wymusił otwarcie utworu — fallback do `/home`).
  2. **Pas górny (1/4), prawa połowa:** skok na **1. slajd** bieżącej piosenki.
  3. **Pas środkowy (1/2), lewa połowa:** poprzedni slajd; **LongPress** — otwarcie **Edytora** utworu (chyba że włączona jest globalna blokada edycji).
  4. **Pas środkowy (1/2), prawa połowa:** następny slajd; **LongPress** — otwarcie **Edytora** utworu.
  5. **Pas dolny (1/4, pełna szerokość):** włączenie **Czarnego Ekranu**.
- **Czarny Ekran** dzieli się na **2 równe strefy dotyku**: lewa — **powrót do Śpiewnika**, prawa — **powrót do bieżącego utworu** (wyłączenie Czarnego Ekranu).
- **Brak `AppBar`** — maksymalna powierzchnia slajdu; dyskretna półprzezroczysta ikonka rozmiaru czcionki u góry (centrowana między dwoma strefami górnego pasa, nad wszystkim).
- Tryb `AUTO` skaluje tekst **w 2D w czasie rzeczywistym** (dopasowanie do szerokości i wysokości z rezerwą na dolny pas 1/4 i licznik slajdów).
- Licznik `Slajd X / Y` w prawym dolnym rogu; haptyka przy zmianach slajdów.

### B. Gitara (`GuitaristView`) / Instrument (`InstrumentalistView`) — 3 przesuwane karty
- Wspólny dla obu ról układ: `PageView` (`DraggablePageView` — obsługa palca, myszy, trackpada i stylusa) z **startem na karcie środkowej** (`initialPage: 1`):
  **`Tekst ← Akordy → Notatki`**
  1. **Karta 1 – Tekst ciągły:** cały tekst utworu łącznie (slajdy łączone po usunięciu `---`).
  2. **Karta 2 (środkowa, domyślna) – Akordy:** wybrany zestaw tonacji w czcionce `monospace` z zachowaniem 100% białych znaków; na start wybierany **zestaw domyślny profilu** (`chord_sets.defaultProfileIds`); pasek szybkiego przełączania zapisanych zestawów.
  3. **Karta 3 – Notatki muzyka:** notatki aktywnego profilu (`songId` + `profileId`), z możliwością podejrzenia notatek innych profili.
- **Sceniczne notatki edytowane przez `LongPress`** na karcie notatek — arkusz edycji zapisywany przez `saveMusicianNoteProvider`.
- Dolny pasek zakładek (`PageTabBar Tekst | Akordy | Notatki`) — przełącznik widoczności per profil; po jego ukryciu karty przełączane są wyłącznie przeciąganiem.
- Klikalne etykiety dolnego paska przerzucają bezpośrednio na daną kartę.

**Gitara (`GuitaristView`):**
- Na górze karty Akordy: **oryginalna `Tonacja` z domyślnego zestawu profilu** oraz **`Capo` per profil** — każdą z linii osobno włącza/wyłącza przełącznik widoczności profilu. To całość nagłówka karty — **kontrolka transpozycji nie występuje w tym układzie** (przełącznik `Transpozycja` dotyczy wyłącznie `InstrumentalistView`).

**Instrument (`InstrumentalistView` — także inne role instrumentalne):**
- **Bez Capo** — na górze karty Akordy pokazywana jest **oryginalna `Tonacja`** oraz **wyraźna kontrolka transpozycji −12..+12 półtonów**: przyciski **`−1` / `+1`** i odczyt wartości w formacie np. `+2` / `0` / `-3`; **kliknięcie odczytu resetuje wartość do 0**. Kontrolka podlega temu samemu profilowemu przełącznikowi `Transpozycja` (domyślnie włączony) oraz **globalnej blokadzie scenicznej** (StageLock).
- Akordy sekcji utworu wyświetlają się **bez zmian — w oryginalnym zapisie z bazy**.

**Mechanika wartości transpozycji (układ `InstrumentalistView`):**
- Transpozycja to **ustawienie informacyjne dla instrumentu**: podaje, jaką wartość **Transpose** muzyk ma ustawić w swoim instrumencie (analogicznie do wartości **Capo** dla gitarzysty). Aplikacja **nie przelicza** na ekranie ani akordów, ani tonacji — oba elementy są zawsze wyświetlane w oryginalnej postaci z bazy.
- Wartość (int z zakresu **−12..+12**, domyślnie `0`) jest zapisywana **trwale per `songId` + `profileId`** w `SharedPreferences` (klucz `transposition_<songId>_<profileId>`) — tym samym kanale persystencji co flagi widoku per profil (klucze `profile_<nazwa>_<profileId>`, m.in. „Pokaż kapodaster (Capo)”); przetrwa restart aplikacji i jest niezależna dla każdego utworu oraz profilu.
- Przy aktywnej **globalnej blokadzie edycji scenicznej** kontrolka jest nieaktywna — dotknięcie pokazuje komunikat „Edycja zablokowana w Ustawieniach”.

### C. Perkusja — 3 przesuwane karty z metronomem
- Ten sam układ 3 kart ze **startem na karcie środkowej**: **`Tekst ← Metronom → Notatki`**.
- **Karta Metronom (środkowa):** duży odczyt **BPM** i **metrum** (`songs.bpm`, `songs.timeSignature`), **lampka mrugająca w tempie BPM**, przełącznik włącz/wyłącz metronom (`metronomeProvider`).
- Karty Tekst i Notatki — jak u instrumentalisty; LongPress otwiera edytor (z blokadą).

### D. Skrzypce — 3 przesuwane karty (`ViolinistView`), zoptymalizowane pod słaby wzrok
- Ten sam układ 3 kart ze **startem na karcie środkowej**: **`Tekst ← Tytuł → Notatki`**.
- **Karta Tytuł (środkowa, domyślna):** brak akordów; na górze — jeśli profil włączył `Tonacja` — duża, wyraźna **tonacja** wybranego zestawu (domyślny dla profilu wg `defaultProfileIds`); w części zasadniczej **tytuł piosenki, każde słowo w osobnej linii**, wyśrodkowany i skalowany 2D `AUTO` (binary search `TextPainter`) tak, że **najdłuższe słowo** maksymalnie wypełnia szerokość ekranu, a wszystkie linie mieszczą się w oknie bez przewijania; ręczne tryby czcionki wybierają rozmiar stały.
- Karty Tekst i Notatki — jak u instrumentalisty; LongPress otwiera edytor (z blokadą).

### E. Realizator — 2 przesuwane karty (`SoundEngineerView`)
- Układ `DraggablePageView` z **startem na prawej karcie** (`initialPage: 1`): **`Tekst ← Notatki`**.
- **Karta 1 (lewa) – Tekst ciągły:** cały tekst utworu bez akordów (`ContinuousLyricsView`, analogicznie jak u Skrzypiec i Perkusji) — wspólne rozmiary czcionek, przewijanie i `SafeArea`; **`LongPress`** otwiera edytor utworu (z blokadą sceniczną).
- **Karta 2 (prawa, startowa) – Notatki realizatora:** duży, wyraźny **tytuł piosenki** na górze oraz bezpośrednio poniżej sekcja **notatek realizatora** dla danego utworu i profilu (`songId` + `profileId`) z **reaktywnym odświeżaniem** — każdy zapis zwiększa `songDatabaseRevisionProvider`, więc zmiany notatek pojawiają się na ekranie bez ponownego otwierania utworu.
- Edycja notatek przez **`LongPress`** na karcie lub dyskretną **ikonkę edycji** obok nagłówka sekcji — arkusz edycji zapisywany przez `saveMusicianNoteProvider`. Bez aktywnego profilu `LongPress` otwiera edytor utworu (z blokadą sceniczną).
- **Rozmiary czcionek:** karta Notatek podpięta jest do wspólnego `fontSizeProvider` — tryby ręczne (`MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`) skalują proporcjonalnie tekst notatek i tytuł, a tryb `AUTO` dopasowuje całą zawartość karty (tytuł + notatki) do obszaru wewnątrz `SafeArea` w 2D (binary search `TextPainter`, identyczny styl pomiaru i renderu: sztywne `letterSpacing: 0.0`, `inherit: false`, `TextScaler.noScaling`) z dolnym progiem **14 px** dla tekstu notatek — długie notatki pozostają czytelne i przewijalne w pionie, bez wychodzenia poza poziome marginesy.
- Dolny pasek zakładek (`PageTabBar Tekst | Notatki`) — przełącznik widoczności per profil; po jego ukryciu karty przełączane są wyłącznie przeciąganiem.

## 7. Śpiewnik (HomeScreen)
- **Zwijany górny `AppBar`:** chowa się po dotknięciu ikony „oko” w rogu, a ponownie pokazuje przeciągnięciem w dół od górnej krawędzi — zwalnia placek na listę utworów.
- **Stały baner wyszukiwania** na górze listy; filtrowanie w locie podczas wpisywania.
- **Wyszukiwarka 2-stopniowa (Drift):**
  1. Najpierw sekcja **„Tytuły, tytuły alternatywne i tagi”** (`titleMatches` — z podtytułami `Tag: …` oraz `→ Tytuł główny` dla trafień w tytuł alternatywny).
  2. Poniżej sekcja **„Dopasowania w treści”** (`lyricsMatches`) — kafelki utworów wyświetlają **podgląd trafionej linijki tekstu** (pierwsza linijka zawierająca zapytanie, case-insensitive; `maxLines: 2`).
- **Szachownica liter** (`LetterGrid` — `GridView` dużych kafelków z aktywnymi literami) nad listą wyników.
- **Boczny pasek szybkiego przewijania** (`AlphabetBar`, prawa krawędź, pełna wysokość): skok do sekcji literowej; symbol **`#` zawsze przeskakuje do sekcji tagów** na dole listy. Dołek paska (32 px + `MediaQuery.viewPaddingOf(context).bottom`) zostaje zawsze powyżej dolnego paska nawigacji Androida — lista przewija się pełnym ekranem, ale stały pasek liter nie zasłania go.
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
- `sync_request` / `sync_payload`: pełne snapshoty bazy (`SyncSnapshot`: utwory jako `SyncSongBundle` + **profile** + **notatki**) wymieniane dwukierunkowo — klient wysyła swój snapshot razem z `sync_request`, Master scal go i odpowiada `sync_payload`; odpowiedzi z synchronizacji innych klientów rozgłaszane do wszystkich urządzeń są scalane w tle.
- **Zachowanie `defaultProfileIds` w synchronizacji:** każdy zestaw akordów w snapshotach niesie swoją listę `defaultProfileIds` — przypisania domyślnych zestawów do profili są odtwarzane zarówno przy scalaniu utworu o zduplikowanej treści (dodanie brakujących zestawów), jak i przy pełnym zapisie utworu, więc domyślne akordy per profil przetrwają synchronizację na każdym urządzeniu.
- **Deduplikacja utworów po treści:** utwór przychodzący z nieznanym `UUID`, ale o tym samym **znormalizowanym tytule i tekście** (`\r\n` → `\n`, `trim()`, `toLowerCase()`, klucz z separatorem NUL) nigdy nie tworzy duplikatu w `songs` — jego dzieci (tytuły alternatywne, zestawy akordów pasujące po `key`/`capo`/`chords`, tagi) są dołączane do istniejącego utworu, a notatki muzyków są przepinane na jego `id`.
- **Notatki** powiązane z `(songId, profileId)` — uwagi *„Gitara 1”* nie nadpisują *„Gitara 2”* ani *„Pianino”*; przy scalaniu nowsze `updatedAt` wygrywa per piosenka; muzyk zachowuje swoje notatki na każdym urządzeniu.
- **Profile** scalane per `profileId` — nieznane profile drugiego urządzenia są wstawiane, lokalna wersja zachowuje priorytet.
- **Konflikty** (ten sam `UUID`, różne treści): **ekran diff** (`sync_conflict_diff_screen`) z porównaniem obu wersji i wyborem wersji do zapisania (domyślnie nowsza).

### Inteligentne łączenie profili muzyków (Master ↔ Klient)
- Klient w `auth_request` zgłasza swój **aktywny profil** (`profileId`, nazwa i rola profilu jako `deviceName`/`role`).
- **Korelacja odpowiedzi:** każdy `auth_request` niesie `requestId`, a Master oddaje go w `auth_response` — odpowiedź do wcześniejszego zapytania nigdy nie może zostać przyjęta za odpowiedź do nowszego (serwer nie wysyła już bezpowiązanego `password_required` bezpośrednio po połączeniu; starsze klienty bez `requestId` działają bez zmian).
- Po udanej autoryzacji Master zawsze wysyła **wyrok dopasowania** dla zgłoszonego profilu: **`profile_match`** (`matchedProfileId`, `name`, `role`), gdy w jego bazie istnieje profil o **tej samej nazwie i roli** (case-insensitive, `trim()`) z **innym `profileId`**, albo **`profile_match_clear`**, gdy nie ma. Pierwsza synchronizacja bazy klienta **czeka na ten wyrok** (z krótką tolerancją na serwer, który wyroku nie wyśle) — lokalny profil-potencjalny duplikat nie trafia na Mastera przed decyzją użytkownika.
- Klient, który dla danego serwera nie ma jeszcze powiązania w `SharedPreferences`, wyświetla okno dialogowe: *„Na serwerze Master istnieje już profil ‘<Nazwa> (<Rola>)’. Czy połączyć z istniejącym profilem (zachowasz jego notatki i domyślne akordy)?”* z przyciskami **„Połącz z istniejącym”** oraz **„Użyj jako nowy profil”**.
- **Okno jest globalne:** hostuje je `ProfileMergeDialogHost` w korzeniu aplikacji (`main.dart`, nad nawigatorem routera) — pojawia się **na dowolnym ekranie** (śpiewnik, widok utworu, konfiguracja…), niezależnie od tego, w którym miejscu aplikacji klient połączył się z Masterem; własny nawigator hosta stawia okno nad każdą trasą routera.
- **„Połącz z istniejącym”** (`mergeProfileInto` w jednej transakcji):
  - notatki lokalnego profilu są przepinane na `matchedProfileId` — per piosenka wygrywa nowsze `updatedAt` (żadna strona nie traci notatek),
  - powiązania `chord_sets.defaultProfileIds` wskazujące na stary profil są przepinane (bez duplikatów),
  - lokalny wpis `musician_profiles` jest podmieniany na `matchedProfileId` (lub usuwany, gdy wersja Mastera jest już zsynchronizowana),
  - aktywny profil w `SharedPreferences` jest aktualizowany do `matchedProfileId`, a powiązanie `host:port → profileId` zapisywane — kolejne połączenia scalają profil **automatycznie, bez okna**,
  - natychmiast uruchamiana jest ponowna synchronizacja bazy, aby pobrać notatki i domyślne akordy powiązanego profilu.
- **„Użyj jako nowy profil”**: lokalny profil pozostaje bez zmian, a dla tego serwera zapisywany jest znacznik odmowy — okno nie pojawia się ponownie przy kolejnych połączeniach.

## 9. Edytor utworu i Import/Eksport
- **Edytor (z ochroną przed utratą niezapisanych zmian):** tytuł główny, dynamiczna lista tytułów alternatywnych, tagi tematyczne, dynamiczna lista zestawów akordów (`Tonacja`, `Capo`, `Akordy`, **Domyślny zestaw dla profili** — multiselect `defaultProfileIds`), tekst piosenki (slajdy `---`) oraz notatki profilowe.
- **Importer PowerPointa (`.pptx` / `.ppsx`):** formularz z zakresem slajdów spisu treści, odczyt hiperłączy z XML (`archive` + `xml`), grupowanie tytułów do tego samego slajdu i interaktywny monit (`RadioButton`) wyboru tytułu głównego; grouping slajdów piosenki do pola `lyrics`; wykrywanie duplikatów (`song_duplicate_detector`).
- **Import / Eksport ZIP (`.txt` UTF-8 w formacie Funtownika):** składnia `TITLE:`, `ALT:`, `KEY:`, `CAPO:`, `CHORDS:`, `LYRICS:`, `NOTES:` z raportem i wykrywaniem duplikatów.
- **Import / Eksport `.json`:** pełna kopia zapasowa bazy (profile i notatki włącznie).

## 10. Kluczowe zależności (stan `pubspec.yaml`)
`flutter_riverpod ^3.5.0`, `go_router ^18.1.4`, `drift ^2.35.4` (+ `drift_dev`, `sqlite3_flutter_libs`, `sqlite3_wasm` dla Web), `bonsoir ^7.1.6`, `shelf ^1.4.3`, `shelf_web_socket ^3.0.0`, `web_socket_channel ^3.0.3`, `wakelock_plus ^1.8.2`, `file_picker`, `archive`, `xml`, `uuid`, `freezed`, `shared_preferences`.