# Zasady projektu Flutter

## Lokalizacja projektu Flutter (WAŻNE)
- Cały kod aplikacji Flutter (`pubspec.yaml`, `lib/`, `test/`, `android/`, `ios/`, `macos/`, `web/`) znajduje się w podkatalogu **`app_projekt/`** (a nie w katalogu głównym repozytorium).
- Wszystkie polecenia `flutter ...` oraz `dart ...` uruchamiaj wyłącznie wewnątrz `app_projekt/` (np. `cd app_projekt && flutter analyze && flutter test`).
- W katalogu głównym repozytorium znajdują się wyłącznie dokumentacja (`CLAUDE.md`, `README.md`, `SPECYFIKACJA.md`), licencja (`LICENSE`), źródło AltStore (`apps.json`) oraz skrypt wydaniowy (`release.sh`).
- Aktualny stan (22.12.2026): wersja aplikacji 0.1.20 (build 20); `flutter analyze` bez uwag, testy 215/215 zielone.

## Stos technologiczny i architektura
- Używaj nowoczesnego Fluttera 3.x (Material 3) oraz null-safe Dart.
- Stosuj architekturę opartą na funkcjach (feature-first: `lib/features/<nazwa>/data`, `domain`, `presentation`).
- Zarządzanie stanem: używaj `flutter_riverpod` (unikaj przestarzałych wzorców i nadmiernego używania `setState` dla logiki biznesowej).
- Nawigacja: używaj `go_router`.

## Zasady generowania kodu
- Zawsze rozdzielaj logikę biznesową od warstwy UI (widgety powinny być możliwie proste i reużywalne).
- Używaj `const` wszędzie tam, gdzie to możliwe, dla optymalizacji wydajności.
- Po każdej większej zmianie w kodzie uruchom w terminalu `flutter analyze` i `flutter test` oraz napraw wszystkie ostrzeżenia, błędy i testy przed zakończeniem zadania (kryterium przyjęcia: analyze bez uwag, wszystkie testy zielone — stan audytu 21.12.2026: 0 uwag, 169/169 testów).
- Komunikuj się ze mną w języku polskim, ale nazwy zmiennych, klas i komentarze w kodzie pisz po angielsku.
- W przypadku zapytań Drift używaj składni `(db.select(t)..where(...)).get()` oraz `isIn(...)` zamiast `contains(...)`.
- W przypadku Riverpod używaj `AsyncValue` z metodą `.when(data: ..., loading: ..., error: ...)` zamiast `AsyncSnapshot`.

## Riverpod 3.5
- W Riverpod 3.5 nie używamy `StateProvider` ani `.valueOrNull` — używamy `NotifierProvider` oraz `.value` / `.when(...)`.

## Zasady domenowe (BandSync)
- Nigdy nie przeliczaj akordów ani tonacji przy transpozycji — wartość −12..+12 półtonów (`InstrumentalistView`, klucz `transposition_<songId>_<profileId>`) jest wyłącznie informacyjna dla ustawienia Transpose w instrumencie; akordy i tonacja są zawsze wyświetlane w oryginalnym zapisie z bazy. Kontrolka transpozycji nie występuje w `GuitaristView` (Gitara).
- Czcionka `AUTO`: skalowanie 2D (szerokość i wysokość) z dolnymi progami — **6 px dla akordów** (karta akordów nigdy nie przewija się poziomo) i **14 px dla tekstu ciągłego**; pomiar `TextPainter` musi używać identycznego stylu co render (sztywne `letterSpacing`, monospace dla akordów), a w poziomie mierzy wewnątrz `SafeArea` (nigdy pełny `MediaQuery.size` sprzed `SafeArea`). Wyjątek slajdów Wokal (`VocalistSlidesView`): górny limit AUTO podniesiony do **300 px** (domyślnie 96), interlinia zwężona do **1.1** (domyślnie 1.35), minimalne marginesy (5 px w poziomie / 5 px w pionie) i **brak dolnej rezerwy** — tekst jest dopasowywany do pełnej wysokości slajdu i ma wypełniać ekran projektora/iPada (wzór PowerPoint); parametry `maxAutoSize`/`lineHeight` w `LyricsText`.
- Widok Wokal (`VocalistSlidesView` / `VocalistStageView`): główny ekran slajdów jest wolny od jakichkolwiek elementów sterujących (projektor) — **dwie niezależne kontrolki rozmiaru czcionki** („Slajdy” → `songFontSizeModeProvider`, „Notatki” → `notesFontSizeModeProvider`) znajdują się w górnym pasku ekranu notatek (`VocalistNotesScreen`) obok przycisku powrotu do slajdów; nawigacja pionowa `PageView`: **swipe w górę ze slajdów otwiera notatki**, swipe w dół / uchwyt w górę wraca do slajdów; licznik `Slajd X / Y` to nakładka `Positioned` w prawym dolnym rogu `Stack` (nie zabiera wysokości kontenerowi z tekstem).
- Notatki: karta notatek własnych (`OwnNotesCard`, wszystkie role) ma **stały tytuł utworu 20 px i stały nagłówek 14 px** (chrom — nie skalują się; skaluje się tylko treść notatki); pełnoekranowe skalowanie tytułu obowiązuje wyłącznie na karcie Tytuł roli Skrzypce. **„Notatki zespołu”** (`TeamNotesView`) to skrajnie prawa karta każdego układu ról oraz prawa zakładka `VocalistNotesScreen` — dane agreguje Master (komunikat `team_notes`), widoczne tylko w aktywnej sesji, własna notatka aktywnego profilu odfiltrowana.
- Zestawy akordów: **„Wyświetlaj dla”** (`chord_sets.visibleProfileIds`, schemat bazy **v4**) to ścisły filtr widoczności na ekranach Gitara/Instrument (brak przypisania = brak wyświetlania; `NULL` = wiersz legacy dziedziczący `defaultProfileIds`); **„Domyślny dla”** (`defaultProfileIds`) jest wzajemnie wykluczający się per profil — bez globalnego RadioButtona (`isDefault` to kolumna legacy utrzymywana automatycznie).
- Tryb poziomy (Dynamic Island/wycięcie): cała zawartość widoków scenicznych obejmuje `SafeArea` (margines lewy/prawy i dolny); wyjątek — siatka stref dotyku Wokalu pokrywa cały ekran.
- Android: nazwa aplikacji `BandSync`, pakiet `io.github.msterna.bandsync`; uprawnienia mDNS/Wi-Fi (`CHANGE_WIFI_MULTICAST_STATE`, `NEARBY_WIFI_DEVICES` z `neverForLocation`) w manifeście `main`; `windowLayoutInDisplayCutoutMode=shortEdges`; stałe dolne elementy zostają powyżej `MediaQuery.viewPaddingOf(context).bottom` (pilnuje `test/android_navigation_bar_test.dart`).
- Wersja aplikacji jest pobierana dynamicznie z `pubspec.yaml` przez `package_info_plus` (`appVersionProvider`) — nie hardkoduj numeru wersji w kodzie; podbijanie wersji i budowanie paczek odbywa się przez `./release.sh` (katalog główny repozytorium).
- Synchronizacja Wi-Fi: `auth_request` z `requestId` koreluje z `auth_response` (serwer nie wysyła bezpowiązanego `password_required`); po autoryzacji Master zawsze wysyła wyrok `profile_match`/`profile_match_clear`, a pierwsza synchronizacja klienta na niego czeka; dialog łączenia duplikatu profilu jest globalny (`ProfileMergeDialogHost`); snapshoty synchronizacji zachowują `defaultProfileIds` zestawów akordów.
- Synchronizacja bazy (kolejka FIFO + 3-warstwowe konflikty): na Masterze tylko jeden klient prowadzi rundę synchronizji (mutex) — pozostali czekają w kolejce FIFO i dostają `sync_queued` (pozycja + nazwa aktywnego urządzenia); blokada zwalnia (i startuje następny klient) po `sync_ack` z decyzjami konfliktów, przy rozłączeniu gniazda lub po 3-minutowym bezpieczniku bezczynności (`syncLockIdleTimeout`). Utwory dopasowywane regułą 3 priorytetów (`matchSyncSongs`): exact UUID → zbiór tytułów `{title, ...altTitles}` (trim+lowercase, dopasowanie 1:1) → nowy utwór (dodawany bez pytania). Konflikty rozwiązywane są na `SyncConflictDiffScreen` w 3 niezależnych warstwach: **A (tekst + metadane)** — Wersja A (lokalna) / Wersja B (zdalna / Master) / Utwórz nowy (para rozdziela się na dwa współistniejące utwory: ta sama UUID → lokalny pod nowy UUID, zdalny przejmuje pierwotne id; dopasowana po tytule — różne UUID — bez duplikatu lokalnego, bez trzeciego wpisu w bazie; warstwy B i C są pomijane dla takiej pary); **B (zestawy akordów)** — identyczne scalane automatycznie (suma `visibleProfileIds`/`defaultProfileIds`), różnice: Dodaj jako nowy zestaw / Zamień z istniejącym (przypisania profili zamienianego zestawu przechodzą na wynik) / Pomiń; **C (notatki)** — notatki innych profili scalają się automatycznie Master→Klient (nowszy `updatedAt`), własna notatka aktywnego profilu: Zachowaj z urządzenia A / Użyj z urządzenia B / Połącz (separator `---`).
- Interfejs musi pozostawać w pełni po polsku — brak znaków cyrylicy (pilnuje tego `test/localization_audit_test.dart`); nowe łańcuchy UI zawsze po polsku.

## Ochrona kontekstu (Claude Code)
- Nigdy nie czytaj plików generowanych (`*.g.dart`, `*.freezed.dart`) ani zawartości katalogów `build/`, `.dart_tool/`.
- Przy czytaniu dużych plików źródłowych (>300 linii) zawsze używaj parametrów `offset` i `limit` (maksymalnie 250 linii na raz).
- Przy poleceniach `Bash` ograniczaj długie logi (np. `| tail -n 50`).
- Nigdy nie przeszukuj ani nie czytaj zawartości katalogu `tmp_pptx_inspect/` (przejściowa paczka robocza z rozpakowanymi plikami PPTX — audyt kodu tego nie wymaga).
- Przy debugowaniu testów uruchamiaj pojedynczy plik testowy (flutter test ścieżka/do_testu.dart) zamiast całego pakietu i nigdy nie wykonuj więcej niż 3 prób naprawy tego samego błędu bez zatrzymania i zapytania użytkownika.
- Nie wykonuj nadmiarowego rozpoznania repozytorium — po przeczytaniu wskazanych w prompcie plików od razu przejdź do edycji kodu.
- Nigdy nie odczytuj plików graficznych (`.png`, `.jpg`, `.webp`, `.ico`) narzędziem `Read`.
- Pracuj bezpośrednio w głównym wątku (NIE uruchamiaj subagentów / Task tool).
- Nigdy nie wykonuj `git push` bez wyraźnego polecenia użytkownika — tylko lokalne commity.
