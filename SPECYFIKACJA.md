# Specyfikacja projektu: BandSync (Prompter Sceniczny i Synchronizator Zespołu)

> Dokument odzwierciedla **aktualny stan wdrożenia** aplikacji (stan na 27.12.2026).

**Stan weryfikacji (audyt kodu):** `flutter analyze` — **0 uwag**; `flutter test` — **300/300 testów przechodzi**.

## 1. Platformy i fundamenty technologiczne
- **Platformy:** iOS, Android, macOS, Windows oraz **Web** (z jednej bazy kodu Flutter 3.x, Material 3, null-safe Dart).
- **Architektura:** feature-first (`lib/features/<nazwa>/data`, `domain`, `presentation`), logika biznesowa oderwana od UI.
- **Zarządzanie stanem:** `flutter_riverpod` 3.5 — wyłącznie `NotifierProvider` / `AsyncNotifierProvider` (bez `StateProvider`), odczyt stanu przez `AsyncValue.when(data:, loading:, error:)`.
- **Nawigacja:** `go_router` (route `/home`, `/song/<id>`, `/song/<id>/edit`, ekran sesji sieciowej).
- **Baza danych:** lokalny SQLite przez `drift` — **schemat w wersji 4** (`schemaVersion = 4`), z migracjami `addColumn`.
- **Wsparcie Web:** otwarcie bazy przez `open_connection_io.dart` / `open_connection_web.dart` z workerem WASM (`web/drift_worker.js` + `web/sqlite3.wasm`).
- **Praca offline-first:** pełne działanie bez internetu i chmury. Identyfikatorem piosenki jest `UUID` (dwie różne aranżacje mogą mieć ten sam tytuł).
- **Konfiguracja Androida (Krok 4C-1):**
  - Nazwa aplikacji **`BandSync`** (`android:label` w `AndroidManifest.xml`); identyfikator pakietu **`io.github.msterna.bandsync`** (`namespace` i `applicationId` w `android/app/build.gradle.kts`, `MainActivity` w pakiecie `io.github.msterna.bandsync`); ten sam Bundle ID na iOS i macOS.
  - Uprawnienia (w manifeście `main`, nie tylko `debug`): `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE` (wymagane przez `bonsoir`/mDNS), `NEARBY_WIFI_DEVICES` z flagą `android:usesPermissionFlags="neverForLocation"` (Android 13+ / API 33+ — skany Wi-Fi w bliskim zasięgu **bez wymuszania GPS**) oraz `WAKE_LOCK` (`wakelock_plus` — ekran włączony na scenie).
  - Otwieranie i import plików (`.pptx`, `.ppsx`, `.zip`, `.json`) przez `file_picker` na **SAF** (`ACTION_OPEN_DOCUMENT` / `ACTION_CREATE_DOCUMENT`) — **bez legacy `READ/WRITE_EXTERNAL_STORAGE`** na Androidzie 10–15; w manifeście tylko `<queries>` dla obsługiwanych typów MIME (package visibility Android 11+).
  - **Tryb poziomy i wycięcie kamery:** `android:windowLayoutInDisplayCutoutMode=shortEdges` w `res/values/styles.xml` i `res/values-night/styles.xml` — aplikacja renderuje się pod wycięcie (analogicznie do Dynamic Island na iOS), a `SafeArea` konsumuje wynikające wcięcia. Kolory pasków systemowych (`statusBarColor` / `navigationBarColor`) to `#0D0D0D` — spójne z ciemnym motywem scenicznym.
  - **Ochrona przed dolnym paskiem nawigacji (3 przyciski / gesty, edge-to-edge na Android 15+):** stałe dolne elementy każdego ekranu zostają powyżej `MediaQuery.viewPaddingOf(context).bottom` — dolny pasek zakładek `PageTabBar` (role sceniczne w `SafeArea`), boczny pasek liter w Śpiewniku (lista przewijana pełnym ekranem, pasek unosi się o wcięcie), przyciski akcji (Import w `SafeArea`, „Zapisz" w `AppBar` edytora). Wyjątek celowy: Wokal — siatka stref dotyku pokrywa cały ekran. Zweryfikowane testem widgetowym `test/android_navigation_bar_test.dart` (symulacja Androida 412×915 z paskiem 48 px: wszystkie elementy `y ≤ 867`).
  - Ikony: **adaptacyjne** (API 26+) generowane przez `flutter_launcher_icons` z tego samego `assets/icon/app_icon.png` dla `adaptive_icon_background` i `adaptive_icon_foreground` + legacy `mipmap-*/ic_launcher.png` dla starszych API; `android:icon="@mipmap/ic_launcher"`.
- **Wersja i dystrybucja (CI/CD):** wersja aplikacji pobierana dynamicznie z `app_projekt/pubspec.yaml` przez `package_info_plus` (`appVersionProvider`). Wydania uruchamia skrypt `./release.sh X.Y.Z` (katalog główny repozytorium): podbija wersję w `pubspec.yaml`, tworzy commit `chore: release vX.Y.Z` i anotowany tag `v<X.Y.Z>` (opis wydania = adnotacja taga) oraz pushuje je na `origin`. Tag `v*` uruchamia workflow **`.github/workflows/release.yml`** z trzema równoległymi jobami (osobne nazwy artefaktów, jeden GitHub Release z opisem z adnotacji taga, Flutter 3.50.3):
  - **`release-apk`** (ubuntu-latest): `flutter analyze` + testy, odtworzenie klucza z sekretów, **podpisany `app-release.apk`** (`flutter build apk --release`) jako asset GitHub Release;
  - **`build-ios`** (macos-latest): `flutter build ios --release --no-codesign` → spakowanie **`BandSync.ipa`** (`Payload/Runner.app`) jako asset GitHub Release oraz **automatyczna aktualizacja `apps.json`** w repozytorium (źródło SideStore: wersja, build, rozmiar IPA, URL pobrania z wydania) z push na gałąź domyślną;
  - **`build-windows`** (windows-latest): `flutter build windows --release` → **`BandSync-windows-x64.zip`** (spakowana zawartość `Release/`) jako asset GitHub Release.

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
│   │   │                         # search_bar, song_tile, song_selection_provider — multi-select)
│   │   ├── song_viewer/          # Widok piosenki: vocalist_stage_view, vocalist_slides_view,
│   │   │                         # vocalist_notes_screen, instrumentalist_view, guitarist_view,
│   │   │                         # drummer_view, violinist_view, sound_engineer_view,
│   │   │                         # continuous_lyrics_view, own_notes_card, team_notes_view,
│   │   │                         # chords_card, chord_script_layout, lyrics_text,
│   │   │                         # draggable_page_view, stage_edit_gate,
│   │   │                         # providery: font_size, metronome, live_follow, transposition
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
├── web/                          # drift_worker.js, sqlite3.wasm, index.html
└── windows/                      # platforma Windows: Runner (metadane zasobów „BandSync”)
```

## 3. Schemat bazy Drift (wersja schematu 4)

| Tabela | Kolumny |
|---|---|
| `songs` | `id` (UUID), `title`, `lyrics` (slajdy rozdzielone `---`), **`bpm` (nullable)**, **`timeSignature`**, `createdAt`, `updatedAt` |
| `alt_titles` | `songId` → `songs.id`, `altTitle` |
| `chord_sets` | `songId` → `songs.id`, `key` (tonacja), `capo` (próg kapodastra), `chords` (zapis akordów), `isDefault` (legacy — pierwszy zestaw jest automatycznie oznaczany; wybór w UI odbywa się per profil), **`defaultProfileIds`** (lista ID profili, dla których zestaw jest domyślny), **`visibleProfileIds` (nullable)** (lista ID profili, na ekranach których zestaw się wyświetla; `NULL` = wiersz legacy sprzed v4, repozytorium dziedziczy `defaultProfileIds`, jawna lista — w tym pusta — filtruje ściśle) |
| `song_tags` | `songId` → `songs.id`, `tag` |
| `musician_profiles` | `profileId` (UUID), `role`, `name` |
| `musician_notes` | `songId` → `songs.id`, `profileId` → `musician_profiles.profileId`, `note` |

Migracje (`onUpgrade`): do v2 — `addColumn(songs, songs.bpm)`, `addColumn(songs, songs.timeSignature)`; do v3 — `addColumn(chordSets, chordSets.defaultProfileIds)`; do v4 — `addColumn(chordSets, chordSets.visibleProfileIds)`.

## 4. Profile muzyków (wielokrotni muzycy na jednym instrumencie)
- Przy pierwszym uruchomieniu (oraz w ustawieniach) użytkownik tworzy/wybiera **Profil Muzyka** (`MusicianProfile`):
  - **Kategoria roli:** `Gitara`, `Instrument`, `Perkusja`, `Realizator`, `Skrzypce`, `Wokal` (układ alfabetyczny) — lista ról do wyboru pochodzi z katalogu `MusicianRole.all`; każdy inny (dowolny) zapisany profil otrzymuje pełny układ instrumentalisty. **Kompatybilność wsteczna:** starsze bazy i payloady sieciowe mogą zawierać poprzednie nazwy („Gitarzysta”, „Instrumentalista”, „Perkusista”, „Wokalista”) — wszystkie predykaty rozpoznawania ról akceptują obie formy, a helper `MusicianRole.displayName` normalizuje nazwę do bieżącego słownika (bez migracji bazy).
  - **Nazwa profilu (dowolna):** wielu muzyków na tym samym instrumencie, np. *„Gitara 1”*, *„Pianino”*, *„Wokal 1”*.
  - Każdy profil ma własne `profileId` — do notatek (`musician_notes`), przełączników widoku, domyślnych zestawów akordów (`chord_sets.defaultProfileIds`) i ich widoczności (`chord_sets.visibleProfileIds`).

## 5. Nienegocjowalne zasady muzyczne
- **Brak automatycznej transpozycji:** każdy zestaw akordów zapisywany niezależnie przez użytkownika; widok piosenki pokazuje **zawsze oryginalną tonację i akordy** z bazy. Sceniczna transpozycja półtonowa (−12..+12, sekcja B) to wyłącznie **informacyjne ustawienie wartości instrumentu** (analogicznie do Capo dla gitarzysty) — nie przelicza niczego w aplikacji i nigdy nie modyfikuje zapisanego zestawu.
- **Wiele zestawów akordów (`chord_sets`):** dowolna liczba zestawów na piosenkę; w edytorze każdy zestaw ma dwie sekcje przypisań profili (tylko dla ról wyświetlających akordy — Gitara, Instrument):
  - **„Wyświetlaj dla”** (`visibleProfileIds`, multiselect chipów profili) — **ścisłe filtrowanie widoczności**: zestaw otwiera się na ekranie Gitara/Instrument tylko wtedy, gdy lista profili zawiera aktywny profil; **brak przypisania = zestaw nie wyświetla się nikomu**. Kolumna nullable: `NULL` oznacza wiersz legacy sprzed v4 i wtedy repozytorium dziedziczy `defaultProfileIds` (kompatybilność wsteczna); jawna pusta lista to już pełny brak widoczności.
  - **„Domyślny dla”** (`defaultProfileIds`) — zestaw otwierany domyślnie danemu profilowi; wybór **wzajemnie wykluczający się per profil** w obrębie zestawów utworu (zaznaczenie profilu w jednym zestawie usuwa go z pozostałych), **bez globalnego RadioButtona** — legacy kolumna `isDefault` jest utrzymywana automatycznie (pierwszy zestaw jest domyślny) i nie występuje w interfejsie.
- **Zachowanie białych znaków:** w sekcji `chords` wszystkie spacje, wcięcia i przełamania linii zachowane co do znaku w zapisie i w edytorze (wyłącznie czcionka `monospace`, zero normalizacji w danych). Wyjątek wyświetlania: ewentualne tabulatory w tekście akordów karta renderuje jako pojedyncze spacje — `TextPainter` (pomiar AUTO) i iOS CoreText (render) używają różnych pozycji tabulatorów, a rozbieżność pomiar/render mogłaby wypchnąć dopasowany wiersz poza margines.
- **Indeks górny i dolny akordów (`^`/`_`):** w zapisie sekcji `chords` znacznik `^` (indeks górny, np. `G^sus4`) lub `_` (indeks dolny, np. `C_e`) rozpoczyna indeks ciągnący się do najbliższego białego znaku, kolejnego znacznika lub ukośnika `/` — surowy tekst zapisuje się bez zmian (np. `C^7/G`, `C^7+_d`). Indeks dolny `_` otwiera się **wtedy i tylko wtedy**, gdy znak bezpośrednio przed nim istnieje i nie jest białym znakiem (`C_a`, `a_c`, `/_a` → indeks; `C _a`, `_a` na początku linii, `___` → zwykły tekst); ukośnik `/` **bezpośrednio po znaczniku** włącza się do indeksu (`C_/a` → indeks `/a`), a ukośnik pojawiający się dalej kończy indeks i rozpoczyna zwykły akord basowy (`C^7/G`, `C_a/G`). Renderuje to **wyłącznie karta akordów** (parser `chord_script_parser.dart`): pojedynczy indeks to pomniejszona (~0,65×) czcionka `monospace` wysunięta nad / pod linię bazową, a akord z oboma znacznikami (`C^7+_d`) to zwarty pionowy token (`WidgetSpan` z `Column`, góra nad dołem) — szerokość pudełka indeksu oprata się na **rzeczywistej czcionce indeksu**: pojedynczy = `długość × szerokość znaku` (~0,65× bazy), pionowy = `max(długość góry, długość dołu) × szerokość znaku` (~0,46×) + 1 px zapasu na zaokrąglenia subpikselowe, więc po prawej stronie indeksu nie ma sztucznej pustej przerwy (pojedyncza spacja między `F^7+_c` a `G^6` czyta się jako jedna spacja); samotne `^`/`_` bez treści to zwykłe znaki tekstowe. Pomiar `AUTO` liczy TextSpan z `PlaceholderDimensions` (dokładnie ten sam obiekt co render), więc dopasowany wiersz nie wychodzi poza poziome marginesy karty i nie obcina indeksów (test `chord_script_test.dart`, 393×852). **Tekst piosenki i notatki muzyków nie parsują tych znaczników** — wyświetlają `^`/`_` dosłownie; edytor ma przy polu akordów dyskretną podpowiedź składni.
- **5 trybów rozmiaru czcionki:** `AUTO` (oblicza maksymalny rozmiar w 2D — szerokość i wysokość — na bieżąco, bez przewijania; dla bardzo długich utworów obowiązuje minimum: **14.0 px tekst ciągły** — tekst pozostaje przewijalny, **6.0 px akordy monospace** — dolny próg akordów jest tak niski, że nawet bardzo długi (80–90 znaków) wiersz akordów zmieści się w pełnej bezpiecznej szerokości ekranu i karta akordów w trybie `AUTO` **nigdy nie przewija się poziomo** (przewijanie pozostaje wyłącznie siatką bezpieczeństwa dla trybów ręcznych i tekstu ciągłego poniżej 14 px. W trybie `AUTO` dopasowany wiersz **nigdy nie wychodzi poza poziome marginesy karty** — z marginesami mieści się w 100% na ekranie w pionie i poziomie, szczegóły w sekcji 6 „Bezpieczne marginesy"), `MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`. Wyjątkiem są slajdy Wokalu (sekcja A): AUTO dopasowuje tekst do **pełnej wysokości slajdu** — bez rezerwy na dolny pas, z górnym limitem **300 px**, interlinią **1.1** i marginesami **5 px / 5 px**. Wybór zapisywany i współdzielony między wszystkimi widokami.
- **Blokada wygaszania ekranu:** `wakelock_plus` aktywny w widoku piosenki.
- **Motywy kolorystyczne:** konfigurowalne palety (`AppColorScheme`). Domyślnie: złamana biel `#EDEDED` na głębokiej czerni `#0D0D0D`, akordy `#FFB74D`.
- **Globalna blokada edycji scenicznej:** przełącznik w Ustawieniach (`stageEditLockProvider`) blokuje otwieranie Edytora z widoku piosenki (LongPress) — komunikat „Edycja zablokowana w Ustawieniach” — oraz menu zarządzania utworami w Śpiewniku (LongPress na kafelku — dialog „Edycja zablokowana”, sekcja 7).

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

**Karty notatek we wszystkich rolach (`OwnNotesCard`):** tytuł utworu na karcie notatek to **stały, kompaktowy element — 20 px, nigdy nie skalowany** (tak samo etykietowany nagłówek sekcji — 14 px, bold, bursztynowy); skalowaniu podlega wyłącznie treść notatki, a `AUTO` dopasowuje ją do obszaru pozostałego po odjęciu stałego tytułu i nagłówka (próg **14 px**, pomiar wewnątrz `SafeArea`). Pełnoekranowe skalowanie tytułu zachowano wyłącznie na karcie głównej roli Skrzypce (sekcja D). Skrajnie prawa karta każdego układu to **„Notatki zespołu”** (`TeamNotesView`) — sekcja F.

### A. Wokal — tryb slajdowy bez `AppBar` i bez elementów sterujących
- **Dwustronicowy widok sceniczny (`VocalistStageView`)** — pionowy `PageView`: strona 0 to widok slajdów, strona 1 ekran notatek wokalisty (`VocalistNotesScreen`). **Przesunięcie w górę ze slajdów otwiera notatki**; powrót do slajdów — przesunięcie w dół albo uchwyt powrotu u góry ekranu notatek. Osie się nie wykluczają: poziome swipe nawiguują w obrębie strony (slajdy / zakładki notatek), pionowe przełączają strony.
- Widok slajdów otwiera **widok slajdowy tekstu** (po slajdzie, bez akordów, separator `---`) w **immersywnym pełnym ekranie** (systemowe paski ukryte; szybki swipe od krawędzi tymczasowo odsłania paski bez stałego wyjścia z pełnego ekranu), z pełną nakładką **proporcjonalnej siatki 5 stref dotyku** `1/4 | 1/2 | 1/4` (pas górny i dolny po ćwierci ekranu, pas środkowy — połowa; siatka skaluje się z rozmiarem okna):
  1. **Pas górny (1/4), lewa połowa:** **powrót do Śpiewnika** (bezpieczne wyjście także gdy Master wymusił otwarcie utworu — fallback do `/home`).
  2. **Pas górny (1/4), prawa połowa:** skok na **1. slajd** bieżącej piosenki.
  3. **Pas środkowy (1/2), lewa połowa:** poprzedni slajd; **LongPress** — otwarcie **Edytora** utworu (chyba że włączona jest globalna blokada edycji).
  4. **Pas środkowy (1/2), prawa połowa:** następny slajd; **LongPress** — otwarcie **Edytora** utworu.
  5. **Pas dolny (1/4, pełna szerokość):** włączenie **Czarnego Ekranu**.
- Dodatkowo **szybkie przesunięcia poziome** nawiguują slajdami jak strefy środkowe: swipe w lewo — następny slajd, w prawo — poprzedni (minimalna prędkość zwolnienia 200 px/s odróżnia swipe od drgań palca przy dotknięciu strefy).
- **Czarny Ekran** dzieli się na **2 równe strefy dotyku**: lewa — **powrót do Śpiewnika**, prawa — **powrót do bieżącego utworu** (wyłączenie Czarnego Ekranu).
- **Brak `AppBar` i żadnych elementów sterujących na ekranie slajdów** (czysty ekran projektora) — obie kontrolki rozmiaru czcionki znajdują się na ekranie notatek wokalisty (poniżej).
- **AUTO w slajdach:** tekst w czystej bieli (`#FFFFFF` — maksymalny kontrast na projektorze), wyśrodkowany poziomo, dopasowywany 2D do **pełnej wysokości slajdu** — bez rezerwy na dolny pas ani licznik; górny limit **300 px** (podniesiony ze wspólnego defaultu 96 px), interlinia **1.1** (default 1.35) i marginesy **5 px / 5 px** (`maxAutoSize`/`lineHeight` w `LyricsText`).
- **Licznik `Slajd X / Y`** — nakładka `Positioned` w prawym dolnym rogu (nie zabiera wysokości kontenerowi z tekstem; `SafeArea` omija zaokrąglone narożniki); haptyka przy zmianach slajdów.
- **Ekran notatek wokalisty (`VocalistNotesScreen`)** — zakładki **`Notatki wokalisty | Notatki zespołu`** (`PageTabBar`, przełączanie swipe'em lub kliknięciem; notatki zespołu — sekcja F); w górnym pasku przycisk powrotu do slajdów oraz **dwie niezależne kontrolki rozmiaru czcionki** (kompaktowe, ikona `tT`/`format_size` + etykieta): **„Slajdy”** steruje tekstem rzutowanym na slajdach (`songFontSizeModeProvider`), **„Notatki”** — notatkami wokalisty i notatkami zespołu (`notesFontSizeModeProvider`); ustawienia nie wpływają na siebie wzajemnie.

### B. Gitara (`GuitaristView`) / Instrument (`InstrumentalistView`) — 4 przesuwane karty
- Wspólny dla obu ról układ: `PageView` (`DraggablePageView` — obsługa palca, myszy, trackpada i stylusa) ze **startem na karcie Akordy** (`initialPage: 1`):
  **`Tekst ← Akordy → Notatki → Notatki zespołu`**
  1. **Karta 1 – Tekst ciągły:** cały tekst utworu łącznie (slajdy łączone po usunięciu `---`).
  2. **Karta 2 (startowa) – Akordy:** wybrany zestaw tonacji w czcionce `monospace` z zachowaniem 100% białych znaków; indeksy górne i dolne zapisane znacznikami `^`/`_` (np. `G^sus4`, `C^7+_d`) renderowane pomniejszoną czcionką nad / pod linią bazową — pudełka indeksów mają szerokość rzeczywistej czcionki indeksu, bez sztucznej przerwy po prawej stronie (szczegóły w sekcji 5, punkt „Indeks górny i dolny akordów”); widoczne wyłącznie zestawy przypisane profilowi sekcją **„Wyświetlaj dla”** (`chord_sets.visibleProfileIds` — ścisłe filtrowanie, brak przypisania = brak wyświetlania); na start wybierany **zestaw domyślny profilu** (`chord_sets.defaultProfileIds`), a gdy brak — pierwszy widoczny; pasek szybkiego przełączania widocznych zestawów.
  3. **Karta 3 – Notatki muzyka:** notatki aktywnego profilu (`songId` + `profileId`) na karcie `OwnNotesCard` ze **stałym tytułem utworu (20 px)** — edycja przez `LongPress` lub ikonkę edycji.
  4. **Karta 4 (skrajnie prawa) – Notatki zespołu:** podgląd notatek pozostałych członków zespołu (`TeamNotesView`, sekcja F) — wyłącznie w aktywnej sesji Master/Slave.
- **Sceniczne notatki edytowane przez `LongPress`** na karcie notatek — arkusz edycji zapisywany przez `saveMusicianNoteProvider`.
- Dolny pasek zakładek (`PageTabBar Tekst | Akordy | Notatki | Notatki zespołu`) — przełącznik widoczności per profil; po jego ukryciu karty przełączane są wyłącznie przeciąganiem.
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

### C. Perkusja — 4 przesuwane karty z metronomem
- Ten sam układ 4 kart ze **startem na karcie Metronom** (`initialPage: 1`): **`Tekst ← Metronom → Notatki → Notatki zespołu`**.
- **Karta Metronom:** duży odczyt **BPM** i **metrum** (`songs.bpm`, `songs.timeSignature`), **lampka mrugająca w tempie BPM**, przełącznik włącz/wyłącz metronom (`metronomeProvider`).
- Karty Tekst, Notatki i Notatki zespołu — jak u instrumentalisty; LongPress otwiera edytor (z blokadą).

### D. Skrzypce — 4 przesuwane karty (`ViolinistView`), zoptymalizowane pod słaby wzrok
- Ten sam układ 4 kart ze **startem na karcie Tytuł** (`initialPage: 1`): **`Tekst ← Tytuł → Notatki → Notatki zespołu`**.
- **Karta Tytuł (startowa):** brak akordów; na górze — jeśli profil włączył `Tonacja` — duża, wyraźna **tonacja** wybranego zestawu (domyślny dla profilu wg `defaultProfileIds`, z widocznych zestawów); w części zasadniczej **tytuł piosenki, każde słowo w osobnej linii**, wyśrodkowany i skalowany 2D `AUTO` (binary search `TextPainter`) tak, że **najdłuższe słowo** maksymalnie wypełnia szerokość ekranu, a wszystkie linie mieszczą się w oknie bez przewijania; ręczne tryby czcionki wybierają rozmiar stały. To jedyne miejsce w aplikacji z pełnoekranowym skalowaniem tytułu — na kartach notatek tytuł jest zawsze stały (20 px).
- Karty Tekst, Notatki i Notatki zespołu — jak u instrumentalisty; LongPress otwiera edytor (z blokadą).

### E. Realizator — 3 przesuwane karty (`SoundEngineerView`)
- Układ `DraggablePageView` z **startem na karcie Notatki** (`initialPage: 1`): **`Tekst ← Notatki → Notatki zespołu`**.
- **Karta 1 (lewa) – Tekst ciągły:** cały tekst utworu bez akordów (`ContinuousLyricsView`, analogicznie jak u Skrzypiec i Perkusji) — wspólne rozmiary czcionek, przewijanie i `SafeArea`; **`LongPress`** otwiera edytor utworu (z blokadą sceniczną).
- **Karta 2 (środkowa, startowa) – Notatki realizatora:** **stały, wyraźny tytuł piosenki (20 px, element chromu — nieskalowany)** na górze oraz bezpośrednio poniżej sekcja **notatek realizatora** dla danego utworu i profilu (`songId` + `profileId`) z **reaktywnym odświeżaniem** — każdy zapis zwiększa `songDatabaseRevisionProvider`, więc zmiany notatek pojawiają się na ekranie bez ponownego otwierania utworu.
- Edycja notatek przez **`LongPress`** na karcie lub dyskretną **ikonkę edycji** obok nagłówka sekcji — arkusz edycji zapisywany przez `saveMusicianNoteProvider`. Bez aktywnego profilu `LongPress` otwiera edytor utworu (z blokadą sceniczną).
- **Rozmiary czcionek:** tryby ręczne (`MAŁA`, `ŚREDNIA`, `DUŻA`, `BARDZO DUŻA`) skalują proporcjonalnie **treść notatek** (tytuł i nagłówek są stałym chromem), a tryb `AUTO` dopasowuje treść notatki do obszaru karty pozostałego po odjęciu stałego tytułu i nagłówka, wewnątrz `SafeArea` w 2D (binary search `TextPainter`, identyczny styl pomiaru i renderu: sztywne `letterSpacing: 0.0`, `inherit: false`, `TextScaler.noScaling`) z dolnym progiem **14 px** — długie notatki pozostają czytelne i przewijalne w pionie, bez wychodzenia poza poziome marginesy.
- **Karta 3 (skrajnie prawa) – Notatki zespołu:** `TeamNotesView` (sekcja F) — wyłącznie w aktywnej sesji Master/Slave.
- Dolny pasek zakładek (`PageTabBar Tekst | Notatki | Notatki zespołu`) — przełącznik widoczności per profil; po jego ukryciu karty przełączane są wyłącznie przeciąganiem.

### F. Notatki zespołu (`TeamNotesView`) — skrajnie prawa karta wszystkich układów ról
- **Czytelny sceniccznie, tylko do odczytu opis notatek pozostałych członków zespołu** dla bieżącego utworu — **agregowany przez Mastera sesji** i rozgłaszany klientom protokołem BandSync (komunikat `team_notes`; stan po stronie klienta: `teamNotesProvider` / `teamNotesForSongProvider`).
- **Własna notatka aktywnego profilu jest odfiltrowana** — należy do edytowalnej karty `NOTATKI` i nie jest tu duplikowana.
- **Widoczność zależna od sesji:** karta działa wyłącznie przy aktywnej sesji Master/Slave (uruchomiony serwer Mastera albo połączony Klient); poza sesją pokazuje subtelną podpowiedź, że notatki zespołu są widoczne tylko podczas połączenia; w sesji, gdy nikt nie dopisał notatek — wyraźny stan pusty.
- **Typografia:** stały bazowy rozmiar tekstu notatek **16 px** (linia autora oraz komunikaty stanów brzegowych to chrom — nigdy nie skalują się); na ekranie notatek wokalisty podlega kontrolce **„Notatki”** (`notesFontSizeModeProvider`), w trybie `AUTO` lista zachowuje bazowy rozmiar — to przewijana lista wielu kart, nie jeden dopasowywany blok.

## 7. Śpiewnik (HomeScreen)
- **Zwijany górny `AppBar`:** chowa się po dotknięciu ikony „oko” w rogu, a ponownie pokazuje przeciągnięciem w dół od górnej krawędzi — zwalnia placek na listę utworów.
- **Stały baner wyszukiwania** na górze listy; filtrowanie w locie podczas wpisywania.
- **Wyszukiwarka 2-stopniowa (Drift):**
  1. Najpierw sekcja **„Tytuły, tytuły alternatywne i tagi”** (`titleMatches` — z podtytułami `Tag: …` oraz `→ Tytuł główny` dla trafień w tytuł alternatywny).
  2. Poniżej sekcja **„Dopasowania w treści”** (`lyricsMatches`) — kafelki utworów wyświetlają **podgląd trafionej linijki tekstu** (pierwsza linijka zawierająca zapytanie, case-insensitive; `maxLines: 2`).
- **Szachownica liter** (`LetterGrid` — `GridView` dużych kafelków z aktywnymi literami) nad listą wyników.
- **Boczny pasek szybkiego przewijania** (`AlphabetBar`, prawa krawędź, pełna wysokość): skok do sekcji literowej; symbol **`#` zawsze przeskakuje do sekcji tagów** na dole listy. Dołek paska (32 px + `MediaQuery.viewPaddingOf(context).bottom`) zostaje zawsze powyżej dolnego paska nawigacji Androida — lista przewija się pełnym ekranem, ale stały pasek liter nie zasłania go.
- Sekcje: **Ostatnio otwierane** (10 ostatnich), grupy utworów według pierwszej litery, **sekcja tagów** na samym dole (dotknięcie tagu filtruje listę).
- **Ostatnio otwierane — prawdziwa lista:** sekcja oparta o uporządkowaną listę id utworów w `SharedPreferences` (klucz `recently_opened_song_ids`): `markSongAsOpened` przenosi id na początek listy (deduplikacja, limit 20 zapisanych id), a `getRecentlyOpenedSongs` odtwarza kolejność i pomija id bez wiersza w bazie (przeterminowany wpis może zostać po przerwaniu procesu między zapisami bazy a listy); usunięcie utworu wycina jego id z listy.
- **Zarządzanie utworami (`LongPress` na kafelku):** przy wyłączonej blokadzie edycji scenicznej arkusz actionów **`Usuń`** / **`Zaznacz`**. `Usuń` pyta o potwierdzenie („Czy na pewno chcesz usunąć utwór …?") i usuwa utwór razem z zależnymi wierszami — jedna transakcja kaskady (`deleteSongsByIds`: tytuły alternatywne → zestawy akordów → tagi → notatki muzyków → utwór) — po której wszystkie widoki śpiewnika odświeżają się przez `invalidateSongbookProviders`. Przy aktywnej **globalnej blokadzie edycji scenicznej** (`stageEditLockProvider`) `LongPress` zamiast menu pokazuje dialog **„Edycja zablokowana"** (treść wyjaśnia, że blokada jest włączona w Ustawieniach, z podpowiedzią „Dotknij, aby zamknąć"); dotknięcie dowolnego miejsca treści okna lub tła zamyka je.
- **Tryb wielokrotnego zaznaczania (multi-select):** `Zaznacz` w menu utworu włącza tryb z tym utworem już zaznaczonym (`songbookSelectionProvider` — `NotifierProvider`); kafelki dostają checkboxy (zaznaczone wyróżniają się kolorem `secondaryContainer`), a dotknięcie kafelka przełącza zaznaczenie zamiast otwierać utwór. Zwykły `AppBar` zastępuje **pasek zaznaczenia**: trójstanowy checkbox **„Zaznacz/odznacz wszystko"** działa wyłącznie na utworach aktualnie widocznych (po filtrze wyszukiwania), tytuł pokazuje licznik **„N zaznaczone"** (liczba z przodu, `maxLines: 1` z `ellipsis` — na bardzo wąskich ekranach <360 px wariant minimalny **`(N)`**, żeby liczba nigdy nie była ucinana), a po prawej **„Skasuj"** (szary bez zaznaczeń; po potwierdzeniu usuwa wszystkie zaznaczone utwory i kończy tryb) oraz **„Anuluj"**. Pasek nie ma ikony „chowania" — wejście w tryb wymusza jego rozwinięcie i utrzymuje aż do anulowania lub skasowania. **Gest/przycisk systemowego powrotu wychodzi z trybu** (`PopScope`) zamiast opuszczać ekran.

## 8. Sieć Wi-Fi: Master (serwer) + Klienci

### Master
- Urządzenie-Master uruchamia lokalny serwer **`shelf` + `shelf_web_socket`** i rozgłasza się w sieci przez **mDNS/Bonjour (`bonsoir`**, typ usługi `_bandsync._tcp`).
- Zabezpieczenie hasłem sesji; Klient podaje je tylko przy pierwszym połączeniu (token zapisywany lokalnie — `network_token_store`).
- Karta statusu Master: adresy, stan mDNS, liczba podłączonych klientów.
- **Notatki zespołu:** Master agreguje notatki członków zespołu per utwór i rozgłasza je Klientom komunikatem `team_notes` — źródło danych karty **„Notatki zespołu”** (sekcja 6F).
- **Trwałe zapamiętywanie konfiguracji:** domyślne dane sesji Mastera (m.in. nazwa sesji `BandSync <profil>`) są zapisywane i wypełniają formularz przy kolejnych uruchomieniach.

### Klient
- Tryby: *Graj solo (Offline)*, *Uruchom jako Master*, *Podłącz do serwera (Klient)* — auto-wykrywanie po mDNS plus ręczne IP jako opcja awaryjna; **wybrany tryb jest trwale zapamiętywany** (`SharedPreferences`, klucz `network_mode`) i przywracany przy uruchomieniu.
- **Historia zapisanych serwerów:** karta „saved servers” (`savedServersProvider`) — jedno dotknięcie łączy ponownie, ikona kosza usuwa pojedynczy wpis.

### Status sieci i szybki dostęp (pasek główny)
- **Klikalny wskaźnik stanu sieci** w pasku aplikacji: przy połączeniu z sesją — status Master/Klient na zielono; w trybie lokalnym — stonowany, szary **„Offline”** (ikona `wifi_off`). Dotknięcie wskaźnika **zawsze otwiera ekran sieci i synchronizacji zespołu** — w trybie lokalnym jest to skrót do wyboru trybu i konfiguracji Mastera/Klienta.

### Współpraca na żywo (Live)
- Komunikaty `live_song_changed` / `live_slide_changed`: wybór piosenki lub zmiana slajdu na Masterze otwiera/przesuwa utwór na wszystkich podłączonych klientach (każde urządzenie renderuje zgodnie ze swoją rolą).
- **Śledzenie Live z możliwość swobodnego powrotu do Śpiewnika:** globalny listener w `main.dart` routuje klienta do widoku utworu, ale dolna strefa dotyku / strzałka wstecz zawsze pozwala wrócić do `/home` — także gdy Master wymusił otwarcie utworu.
- **Automatyczna propagacja edycji i usunięć utworów (baza danych na żywo):** zapis utworu w Edytorze (także zapis notatki muzyka) rozgłasza komunikat `live_song_upsert` z pełnym pakietem utworu (tekst, metadane, tytuły alternatywne, tagi, zestawy akordów z przypisaniami profili, notatki), a usunięcie utworu — pojedyncze („Usuń" w Śpiewniku) lub masowe (multi-select) — komunikat `live_song_delete` z listą id; Master zapisuje zmianę u siebie i przesyła ją do wszystkich pozostałych podłączonych Klientów (stemplując `originClientId` — nadawca nie reaguje na własny komunikat), a Klienci stosują zmianę **bez rundy konfliktów** — `SyncConflictDiffScreen` pozostaje wyłącznie dla wykrywania konfliktów w rundzie `sync_request`.
- **Gwarancje kanału live:** własna notatka aktywnego profilu nigdy nie jest nadpisywana pakietem z innego profilu (rozstrzyganie newest-wins per `(songId, profileId)`); usunięcie kaskaduje jedną transakcją (tytuły alternatywne → zestawy akordów → tagi → notatki → utwór) i wycina id z listy „Ostatnio otwierane"; karta „Notatki zespołu" odświeża się po edycji i jest porzucana po usunięciu; Klient publikuje wyłącznie po zakończeniu wstępnej synchronizacji (`initialSyncCompleted`) — zmiany sprzed tego momentu dowozi zwykła runda synchronizacji; cały kanał działa best-effort (błąd wysyłki nie przerywa lokalnej operacji). Testy: `test/live_db_propagation_test.dart` (14 przypadków: jednostkowe API propagacji, integracyjne przez prawdziwe WebSocket, protokół relay Mastera na wire level, wybór kanału `LiveSongPublisher`).

### Dwukierunkowa synchronizacja bazy SQLite
- `sync_request` / `sync_payload`: pełne snapshoty bazy (`SyncSnapshot`: utwory jako `SyncSongBundle` + **profile** + **notatki**) wymieniane dwukierunkowo — klient wysyła swój snapshot razem z `sync_request`, Master scal go i odpowiada `sync_payload`; odpowiedzi z synchronizacji innych klientów rozgłaszane do wszystkich urządzeń są scalane w tle.
- **Zachowanie `defaultProfileIds` w synchronizacji:** każdy zestaw akordów w snapshotach niesie swoją listę `defaultProfileIds` — przypisania domyślnych zestawów do profili są odtwarzane zarówno przy scalaniu utworu o zduplikowanej treści (dodanie brakujących zestawów), jak i przy pełnym zapisie utworu, więc domyślne akordy per profil przetrwają synchronizację na każdym urządzeniu.
- **Kolejka FIFO i mutex synchronizacji na Masterze:** naraz jedną rundę synchronizacji prowadzi jeden klient (`activeSyncClientId`); pozostałe `sync_request` czekają w kolejce FIFO i odbierają status `sync_queued` (pozycja w kolejce + nazwa aktywnego urządzenia). Blokada zwalnia — i rozpoczyna się rundę następnego klienta — gdy dotrze `sync_ack` aktywnego klienta (Master stosuje wtedy jego decyzje per warstwa i rozgłasza uzgodniony snapshot do wszystkich urządzeń), gdy jego gniazdo zostanie zerwane albo gdy zadziała bezpiecznik bezczynności (`syncLockTimeout`, domyślnie 3 minuty).
- **Dopasowywanie utworów regułą 3 priorytetów (`matchSyncSongs`):** 1) exact `UUID`; 2) w przeciwnym razie pierwszy jeszcze niedopasowany lokalny utwór, którego znormalizowany zbiór tytułów (`title` + `altTitles`, trim + lowercase) przecina się ze zbiorem tytułów utworu zdalnego — główny tytuł „Wino” na urządzeniu A i tytuł alternatywny „Wino” na urządzeniu B to ten sam utwór; 3) brak dopasowania: nowy utwór dodawany bez pytania. Dopasowanie jest 1:1 — dwa utwory zdalne o wspólnym tytule nigdy nie łapią tego samego lokalnego wiersza; notatki utworów dopasowanych po tytule są przepinane na lokalny wiersz, więc nigdy nie osierocą pod zdalnym UUID.
- **Notatki** powiązane z `(songId, profileId)` — uwagi *„Gitara 1”* nie nadpisują *„Gitara 2”* ani *„Pianino”*; przy scalaniu nowsze `updatedAt` wygrywa per piosenka; muzyk zachowuje swoje notatki na każdym urządzeniu.
- **Profile** scalane per `profileId` — nieznane profile drugiego urządzenia są wstawiane, lokalna wersja zachowuje priorytet.
- **3-warstwowe rozwiązywanie konfliktów (`SyncConflictDiffScreen`):** gdy warstwy się nie zgadzają, powstaje konflikt z trzema niezależnymi warstwami rozwiązywanymi na ekranie diff (domyślnie sugerowana jest nowsza wersja); klient wysyła decyzje do Mastera w `sync_ack` (format sieciowy `local`/`remote`/`create_new`, `add_new`/`replace`/`skip`, `keep_local`/`use_remote`/`merge_both`), a Master stosuje je symetrycznie (`applyClientResolutions`):
  - **Warstwa A (tekst + metadane — tekst, tytuł, altTitles, tagi, BPM, metrum):** **Wersja A (lokalna)** / **Wersja B (zdalna / Master)** / **Utwórz nowy** — decyzja „Utwórz nowy” rozdziela parę na dwa współistniejące utwory: para dopasowana po tym samym UUID przenosi wersję lokalną pod nowy UUID, a wersja zdalna przejmuje pierwotne id; para dopasowana po tytule (różne UUID) pozostawia id utworu lokalnego nietknięte i dopisuje wyłącznie wersję zdalną — nigdy trzeci wpis w bazie; warstwy B i C są dla takiej pary pomijane;
  - **Warstwa B (zestawy akordów):** zestawy o identycznej treści scalają się automatycznie (suma `visibleProfileIds` i `defaultProfileIds`); każdy różniący się zestaw dostaje jedną decyzję: **Dodaj jako nowy zestaw** / **Zamień z istniejącym** (z wyborem zestawu docelowego — przypisania profili zamienianego zestawu przechodzą na zestaw wynikowy, więc żaden profil nie traci widoczności ani statusu domyślnego) / **Pomiń**;
  - **Warstwa C (notatki):** notatki profili innych niż aktywny nigdy nie rodzą konfliktu — synchronizują się automatycznie Master→Klient (nowszy `updatedAt` wygrywa per utwór); własna notatka aktywnego profilu jest decydowana jako **Zachowaj z urządzenia A (lokalne)** / **Użyj z urządzenia B (Master)** / **Połącz** (oba teksty łączone linią separatora `---`).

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
- **Edytor (z ochroną przed utratą niezapisanych zmian):** tytuł główny, dynamiczna lista tytułów alternatywnych, tagi tematyczne, dynamiczna lista zestawów akordów (`Tonacja`, `Capo`, `Akordy` oraz — dla ról wyświetlających akordy — dwie sekcje przypisań profili: **„Wyświetlaj dla”** (multiselect `visibleProfileIds`, ścisłe filtrowanie widoczności) i **„Domyślny dla”** (`defaultProfileIds`, wzajemnie wykluczające się per profil, bez globalnego RadioButtona)), tekst piosenki (slajdy `---`) oraz notatki profilowe.
- **Importer PowerPointa (`.pptx` / `.ppsx`):** formularz z zakresem slajdów spisu treści, odczyt hiperłączy z XML (`archive` + `xml`), grupowanie tytułów do tego samego slajdu i interaktywny monit (`RadioButton`) wyboru tytułu głównego; grouping slajdów piosenki do pola `lyrics`; wykrywanie duplikatów (`song_duplicate_detector`).
- **Import / Eksport ZIP (`.txt` UTF-8 w formacie Funtownika):** składnia `TITLE:`, `ALT:`, `KEY:`, `CAPO:`, `CHORDS:`, `LYRICS:`, `NOTES:` z raportem i wykrywaniem duplikatów.
- **Import / Eksport `.json`:** pełna kopia zapasowa bazy (profile i notatki włącznie).

## 10. Kluczowe zależności (stan `pubspec.yaml`)
`flutter_riverpod ^3.5.0`, `go_router ^18.1.4`, `drift ^2.35.4` (+ `drift_dev`, `sqlite3_flutter_libs`, `sqlite3_wasm` dla Web), `bonsoir ^7.1.6`, `shelf ^1.4.3`, `shelf_web_socket ^3.0.0`, `web_socket_channel ^3.0.3`, `wakelock_plus ^1.8.2`, `package_info_plus ^10.2.2` (dynamiczna wersja aplikacji), `file_picker`, `archive`, `xml`, `uuid`, `freezed`, `shared_preferences`.