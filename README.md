# BandSync — Prompter Sceniczny i Synchronizator Zespołu

**BandSync** to aplikacja Flutter dla zespołów muzycznych: sceniczny podgląd tekstu i akordów (prompter) z osobnym układem widoku dla każdej roli muzyka, śpiewnik z wyszukiwarką pełnotekstową oraz synchronizacja ustaw i notatek przez lokalną sieć Wi-Fi (bez internetu i chmury).

Pełna specyfikacja funkcjonalna: [SPECYFIKACJA.md](SPECYFIKACJA.md).

## Kluczowe funkcje

### Widok zależny od roli profilu muzyka (6 ról)

| Rola | Dedykowany układ |
|---|---|
| **Gitara** (`GuitaristView`) | 4 przesuwane karty **`Tekst ← Akordy → Notatki → Notatki zespołu`** ze startem na karcie Akordy; karta Akordy pokazuje **oryginalną `Tonację`** oraz **`Capo`** z domyślnego zestawu akordów profilu — **bez transpozycji wcale**; zestawy akordów filtrowane sekcją **„Wyświetlaj dla”** (brak przypisania = zestaw niewidoczny). |
| **Instrument** (`InstrumentalistView` — także inne role instrumentalne: Gitara basowa, Pianino, Klawisz…) | Te same 4 karty, ale **bez Capo**: oryginalna `Tonacja` + **kontrolka transpozycji −12..+12 półtonów** (`−1` / `+1`, klik w odczyt resetuje do 0) — wartość **informacyjna** dla ustawienia Transpose w instrumencie (akordy i tonacja zawsze w oryginalnym zapisie), trwale zapisana per `songId` + `profileId`, nieaktywna przy globalnej blokadzie scenicznej. |
| **Perkusja** | 4 karty **`Tekst ← Metronom → Notatki → Notatki zespołu`**: duży odczyt **BPM** i **metrum**, lampka pulsująca w tempie (akcent na 1. bicie), sceniczny START/STOP, szybkie przyciski tempa (±1/±5) i opcja **auto-startu** metronomu per utwór. |
| **Realizator** (`SoundEngineerView`) | 3 przesuwane karty **`Tekst ← Notatki → Notatki zespołu`** ze startem na karcie **Notatki**: lewa — pełny tekst utworu bez akordów (`ContinuousLyricsView`), środkowa — **stały, kompaktowy tytuł utworu (20 px, nieskalowany)** + sekcja **notatek realizatora** per utwór i profil, edycja przez `LongPress` lub dyskretną ikonkę edycji, **reaktywne odświeżanie** notatek przez `songDatabaseRevisionProvider`; tryby ręczne skalują proporcjonalnie tekst notatek, `AUTO` dopasowuje notatki 2D w obszarze pozostałym po stałym tytule (próg **14 px**). |
| **Skrzypce** (`ViolinistView`) | 4 karty **`Tekst ← Tytuł → Notatki → Notatki zespołu`** — zoptymalizowane pod słaby wzrok: karta Tytuł bez akordów, na górze duża **`Tonacja`**, niżej tytuł utworu **każde słowo w osobnej linii**, skalowany 2D `AUTO` tak, że najdłuższe słowo wypełnia szerokość karty (pełnoekranowe skalowanie tytułu zachowane wyłącznie tutaj). |
| **Wokal** | Tryb slajdowy **bez `AppBar` i jakichkolwiek elementów sterujących** (projektor) — po slajdzie (separator `---`), czysty ekran z dyskretnym licznikiem `Slajd X / Y` jako nakładką w narożniku; skalowanie tekstu **2D `AUTO` do pełnej wysokości slajdu** (limit **300 px**, interlinia **1.1**, marginesy **5/5 px**, bez rezerwy na dolny pas); proporcjonalna siatka **5 stref dotyku** `1/4 \| 1/2 \| 1/4` (góra: powrót do Śpiewnika / skok na 1. slajd, środek: poprzedni/następny slajd + LongPress → edytor, dół: **Czarny Ekran**) plus szybkie przesunięcia poziome (slajdy) i **w górę — Notatki wokalisty** z prawą zakładką **Notatki zespołu** i dwiema niezależnymi kontrolkami czcionki (Slajdy / Notatki). |

> **Kompatybilność wsteczna:** starsze bazy danych i payloady sieciowe mogą wciąż zawierać poprzednie nazwy ról („Gitarzysta”, „Instrumentalista”, „Perkusista”, „Wokalista”) — aplikacja normalizuje je automatycznie (helper `MusicianRole.displayName`), a wszystkie predykaty rozpoznawania ról akceptują obie formy, więc migracja nie jest potrzebna.

### Per-profilowe przełączniki widoku i tryb poziomy

- **Przełączniki widoczności widoku piosenki per profil** (zapis w `SharedPreferences`, klucz `profile_<nazwa>_<profileId>`, domyślnie włączone); ekran Ustawień pokazuje wyłącznie przełączniki dotyczące roli aktywnego profilu (`viewSettingsForRole`):

  | Rola | Przełączniki |
  |---|---|
  | `Gitara` | `Tonacja`, `Capo`, dolny pasek zakładek |
  | `Instrument` (i inne role instrumentalne) | `Tonacja`, `Transpozycja`, dolny pasek zakładek |
  | `Perkusja` | dolny pasek zakładek |
  | `Realizator` | dolny pasek zakładek |
  | `Skrzypce` | `Tonacja`, dolny pasek zakładek |
  | `Wokal` | brak |

- **Dolny pasek zakładek** (`PageTabBar`) przełącza karty kliknięciem etykiety (po jego ukryciu — wyłącznie przeciąganie); działa też na myszy/trackpadzie/stylusie.
- **Tryb poziomy (Landscape) / Dynamic Island:** w poziomie wcięcie boczne jest asymetryczne (~59 px po stronie Dynamic Island, ~20 px po przeciwnej) — cała zawartość widoków scenicznych (tekst, akordy, nagłówki `Tonacja`/`Capo`/`Transpozycja`, przyciski i dolny pasek zakładek) jest obejmowana przez `SafeArea` (margines lewy i prawy oraz dolny), niezależnie od strony wyspy; dopasowanie czcionki **`AUTO`** (2D binary search `TextPainter`) mierzy przestrzeń **wewnątrz** `SafeArea`, nigdy pełny `MediaQuery.size` sprzed niej. Wyjątek: Wokal — siatka stref dotyku pokrywa cały ekran, a treść slajdu i licznik mają własne `SafeArea`.
- **Skalowanie `AUTO`:** dopasowanie 2D (szerokość i wysokość) bez przewijania, z dolnymi progami rozmiaru: **6 px dla akordów** (karta akordów w trybie `AUTO` nigdy nie przewija się poziomo) i **14 px dla tekstu ciągłego** (poniżej progu tekst pozostaje przewijalny); pomiar `TextPainter` używa identycznego stylu co render (sztywne `letterSpacing`), więc domyślne `letterSpacing` motywu nie poszerza dopasowanego wiersza. Wyjątek Wokal: slajd dopasowuje się do **pełnej wysokości ekranu** (bez rezerwy na dolny pas), z górnym limitem **300 px**, interlinią **1.1** i minimalnymi marginesami **5 px / 5 px** — wzór PowerPoint na projektorze/iPadzie.
- **Karty notatek (wszystkie role):** tytuł utworu na karcie notatek to **stały, kompaktowy element (20 px, nieskalowany)**, podobnie jak etykietowany nagłówek sekcji (14 px) — skalowaniu podlega wyłącznie treść notatki, a `AUTO` dopasowuje ją do obszaru pozostałego po stałym tytule i nagłówku; pełnoekranowe skalowanie tytułu zachowano wyłącznie na karcie głównej roli Skrzypce.
- **Android — wycięcie kamery i dolny pasek nawigacji:** manifest stosuje `android:windowLayoutInDisplayCutoutMode=shortEdges` (w poziomie `SafeArea` omija wycięcie przedniej kamery, analogicznie do Dynamic Island), a kolory pasków systemowych to `#0D0D0D` (ciemny motyw sceniczny). Stałe dolne elementy (dolny pasek zakładek `PageTabBar`, boczny pasek liter Śpiewnika, przyciski akcji) zostają zawsze powyżej dolnego wcięcia systemowego (`SafeArea` / `MediaQuery.viewPaddingOf(context).bottom`) — systemowe 3 przyciski nawigacji (albo pasek gestów w edge-to-edge na Android 15+) nigdy ich nie zasłaniają; test: `test/android_navigation_bar_test.dart` (Android 412×915, pasek 48 px).
- **Śpiewnik:** zwijany `AppBar`, wyszukiwarka 2-stopniowa (tytuły/alternatywy/tagi → treść) z podglądem trafionej linijki tekstu, szachownica liter i boczny pasek szybkiego przewijania ze skokiem `#` do tagów. **Zarządzanie utworami:** `LongPress` na kafelku otwiera menu `Usuń` / `Zaznacz` (przy aktywnej blokadzie edycji scenicznej — dialog „Edycja zablokowana", zamykany dotknięciem); usunięcie pojedyncze i masowe (tryb multi-select: checkboxy na kafelkach, pasek `Zaznacz/odznacz wszystko` + licznik `N zaznaczone` (na wąskich ekranach <360 px wariant minimalny `(N)`) + Skasuj/Anuluj, gest wstecz przerywa zaznaczanie) z potwierdzeniem — kaskada usuwa też tytuły alternatywne, zestawy akordów, tagi i notatki utworu; sekcja **„Ostatnio otwierane"** ma prawdziwe źródło danych (kolejka id w `SharedPreferences`, deduplikacja, limit 20, usunięcie utworu wycina jego id z listy).
- **Wiele zestawów akordów na utwór** z dwiema sekcjami przypisań per profil: **„Wyświetlaj dla”** (ścisłe filtrowanie widoczności zestawów na ekranach Gitara/Instrument — zestaw bez przypisania do aktywnego profilu nie wyświetla się nikomu; legacy zestawy bez zapisu dziedziczą listę profili domyślnego) oraz wzajemnie wykluczająca się sekcja **„Domyślny dla”** (domyślny zestaw otwierający się danemu profilowi — bez globalnego RadioButtona); 100% zachowanie białych znaków w czcionce `monospace`; **indeksy górne i dolne akordów** zapisane znacznikami `^`/`_` (np. `G^sus4`, `C_e`, `C^7+_d`) renderują się wyłącznie w karcie akordów jako pomniejszona czcionka wysunięta nad / pod linię bazową — indeks dolny `_` działa bezpośrednio po znaku (np. `C_a`; `C _a` to zwykły tekst), ukośnik bezpośrednio po znaczniku włącza się do indeksu (`C_/a`), a dalej kończy go i zaczyna akord basowy (`C^7/G`); pudełka indeksów mają szerokość rzeczywistej czcionki indeksu (bez sztucznej pustej przerwy po prawej stronie akordu), a pomiar `AUTO` liczy dokładnie te same pudełka co render (brak przepełnienia na wąskich ekranach); tekst piosenki i notatki muzyków wyświetlają te znaki dosłownie (bez parsowania), a edytor akordów ma dyskretną podpowiedź składni; transpozycja ma charakter wyłącznie informacyjny (nigdy nie przelicza akordów ani tonacji).
- **Notatki zespołu (Master/Slave):** skrajnie prawa karta **`Notatki zespołu`** we wszystkich układach ról — agregowana przez Mastera notatki pozostałych członków zespołu dla bieżącego utworu (komunikat `team_notes`), tylko w aktywnej sesji (poza nią — subtelna podpowiedź); w widoku Wokal otwierana gestem przesunięcia w górę jako prawa zakładka ekranu notatek wokalisty.
- **Sieć Wi-Fi (Master/Klient):** serwer na `shelf_web_socket` z rozgłoszeniem mDNS (`bonsoir`), klient z historią zapisanych serwerów, śledzenie na żywo (utwór i slajd) oraz dwukierunkowa synchronizacja lokalnej bazy SQLite z ekranem diff dla konfliktów i inteligentnym łączeniem profili; wybrany tryb (Solo/Master/Klient) i domyślne dane sesji są **trwale zapamiętywane**, a w trybie lokalnym klikalny status **„Offline”** w pasku głównym prowadzi wprost do ekranu sieci i synchronizacji zespołu.
- **Synchronizacja bazy SQLite (kolejka FIFO + 3-warstwowe konflikty):** Master serializuje rundy synchronizacji mutexem — naraz synchronizuje się tylko jeden klient, pozostałe czekają w kolejce FIFO (`sync_queued` z pozycją i nazwą aktywnego urządzenia); blokada zwalnia po `sync_ack` z decyzjami konfliktów, przy rozłączeniu gniazda lub po 3-minutowym bezpieczniku bezczynności. Utwory są dopasowywane regułą 3 priorytetów (exact UUID → zbiór tytułów `{title, ...altTitles}` → nowy utwór), a konflikty rozwiązywane na ekranie diff w trzech niezależnych warstwach: **A: tekst** (Wersja A / Wersja B / **Utwórz nowy** — obie wersje współistnieją jako osobne utwory), **B: zestawy akordów** (identyczne scalają się automatycznie z sumą przypisań profili; różnice: **Dodaj jako nowy zestaw** / **Zamień z istniejącym** z zachowaniem `visibleProfileIds`/`defaultProfileIds` / **Pomiń**), **C: notatki** (notatki innych profili syncują się automatycznie Master→Klient; własna notatka aktywnego profilu: **Zachowaj z urządzenia A** / **Użyj z urządzenia B** / **Połącz** separatorem `---`).
- **Automatyczna propagacja zmian na żywo w aktywnej sesji:** zapis utworu w edytorze (także notatki muzyka) natychmiast trafia na Mastera i wszystkie połączone urządzenia komunikatem `live_song_upsert` (pełny pakiet utworu z akordami i notatkami), a usunięcie utworu (pojedyncze lub multi-select ze Śpiewnika) — `live_song_delete` z kaskadą wszystkich zależnych wierszy i wycięciem id z listy „Ostatnio otwierane". Ten kanał **nigdy nie otwiera ekranu konfliktów** (te pozostają wyłącznie dla rundy `sync_request` przy pierwszym połączeniu), własna notatka aktywnego profilu nigdy nie jest nadpisywana cudzą treścią, a nadawca nie reaguje na własny komunikat (stemplowany `originClientId`); Klient publikuje dopiero po zakończeniu wstępnej synchronizacji. Testy: `test/live_db_propagation_test.dart`.
- **Inteligentne łączenie profili z Masterem (anty-duplikat):** Klient przy `auth_request` zgłasza swój aktywny profil (z `requestId` korelującym odpowiedź — serwer nie wysyła już bezpowiązanego `password_required` po połączeniu); Master wyszukuje w swojej bazie profil o tej samej **nazwie** (case-insensitive, `trim()`) i **znormalizowanej roli** (`MusicianRole.displayName` — akceptuje też nazwy legacy typu „Gitarzysta”) pod **innym `profileId`** i po udanej autoryzacji zawsze wysyła dokładnie jeden wyrok: `profile_match` albo `profile_match_clear` — pierwsza synchronizacja bazy klienta czeka na ten wyrok, więc lokalny duplikat nie trafia na Mastera przed decyzją. Klient (po świeżej instalacji ma nowo wygenerowany UUID) dostaje dialog: **„Połącz z istniejącym”** — przejmuje UUID, notatki i domyślne akordy profilu Mastera (`mergeProfileInto`: notatki przepinane per utwór z priorytetem nowszego `updatedAt`, `relinkProfilePrefs` przenosi per-profilowe ustawienia, tymczasowy duplikat znika z bazy, `active_profile_id` wskazuje profil Mastera, natychmiastowa re-synchronizacja) — albo **„Użyj jako nowy profil”** — oba profile pozostają osobne. Dialog jest **globalny** (host `ProfileMergeDialogHost` w korzeniu aplikacji) — pojawia się na dowolnym ekranie, nie tylko w ekranie sieci. Decyzja jest pamiętana per serwer (`host:port → profileId`/znacznik odmowy w `SharedPreferences`), więc kolejne połączenia scalają profil automatycznie lub już bez okna; do momentu decyzji niepołączony profil jest wyłączany z uploadu snapshotu (`withoutProfile`), więc baza Mastera nie jest zaśmiecana duplikatem.
- **Edytor i import:** tytuły alternatywne, tagi, notatki per profil, import `.pptx`/`.ppsx`, ZIP `.txt` (format Funtownika) i `.json`.
- **Wiele profili muzyków** na jednym instrumencie (np. „Gitara 1”, „Gitara 2”), każdy ze własnymi notatkami i przełącznikami widoku.
- **Pełna polonizacja interfejsu** — zero znaków cyrylicy; pilnowane testem `test/localization_audit_test.dart` przy uruchamianiu aplikacji z `Locale('pl')` + `GlobalMaterialLocalizations.delegates`.

## Stack technologiczny

| Warstwa | Technologia |
|---|---|
| Framework | Flutter 3.x, Material 3, Dart (null-safe); widgety MUI z pakietu `material_ui` (`package:material_ui/material_ui.dart` zamiast `flutter/material.dart`) |
| Architektura | feature-first (`features/<nazwa>/{data,domain,presentation}`) |
| Stan | `flutter_riverpod` 3.5 (`NotifierProvider` + `AsyncValue.when`) |
| Nawigacja | `go_router` |
| Baza danych | `drift` (SQLite), schemat **v4**; na Web przez WASM (`sqlite3_wasm`, worker `drift_worker.js`) |
| Sieć | `shelf` + `shelf_web_socket` (Master), `bonsoir` (mDNS `_bandsync._tcp`), `web_socket_channel` |
| Pozostałe | `wakelock_plus`, `file_picker`, `archive`, `xml`, `uuid`, `freezed`, `shared_preferences`, `path_provider` |

## Struktura projektu

```
app-projekt/
├── SPECYFIKACJA.md          # pełna specyfikacja funkcjonalna
├── README.md
└── app_projekt/
    ├── lib/
    │   ├── core/             # baza danych (Drift v3), usługi
    │   └── features/         # songs, song_viewer, song_editor,
    │                         # musician_profiles, network, settings, backup, import
    ├── assets/icon/          # app_icon.png (1024×1024) — źródło ikony aplikacji
    ├── test/                 # testy widgetowe i jednostkowe
    ├── web/                  # support Web: drift_worker.js + sqlite3.wasm
    ├── windows/              # platforma Windows: Runner (metadane zasobów „BandSync”)
    └── pubspec.yaml
```

## Uruchomienie i testy

```bash
cd app_projekt
flutter pub get
flutter run            # lub: flutter run -d chrome (Web)
```

Kod generowany Drift/freezed (`.g.dart`, `.freezed.dart`) jest **za-commitowany do repozytorium** — `build_runner` uruchamia się tylko po zmianie modeli bazy lub klas `freezed`:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Weryfikacja (kryterium przyjęcia zmian; stan audytu 27.12.2026: `flutter analyze` — 0 uwag, `flutter test` — **300/300** testów przechodzi):

```bash
flutter analyze        # bez ostrzeżeń i błędów
flutter test           # wszystkie testy widgetowe i jednostkowe
flutter build apk --debug   # opcjonalnie: pełna kompilacja Androida (Gradle + manifest)
```

Wymagany Flutter 3.x (Dart ^3.14); do pracy sieciowej urządzenia muszą znajdować się w tej samej sieci Wi-Fi (na macOS/iOS zezwól na mDNS/Bonjour).

### Android

- Nazwa aplikacji: **BandSync**; identyfikator pakietu: **`io.github.msterna.bandsync`** (`namespace` / `applicationId` w `app_projekt/android/app/build.gradle.kts`; ten sam Bundle ID na iOS i macOS).
- Uprawnienia w `app_projekt/android/app/src/main/AndroidManifest.xml` (main, nie tylko debug): `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE` (mDNS/`bonsoir`), `NEARBY_WIFI_DEVICES` z `neverForLocation` (Android 13+, bez GPS) i `WAKE_LOCK` (wakelock sceniczny).
- Import plików (`.pptx` / `.ppsx` / `.zip` / `.json`) działa przez `file_picker` na SAF — **bez** starszych uprawnień do pamięci na Androidzie 10–15.
- Tryb poziomy: `windowLayoutInDisplayCutoutMode=shortEdges` (wycięcie kamery obsługiwane przez `SafeArea`), paski systemowe w kolorze `#0D0D0D`.

## Wydania i CI/CD (GitHub Actions)

Wersja aplikacji jest pobierana dynamicznie z `app_projekt/pubspec.yaml` przez `package_info_plus` (`appVersionProvider`) — nigdy nie jest hardkodowana w kodzie. Cykl wydania zaczyna się od skryptu w katalogu głównym repozytorium:

```bash
./release.sh 0.1.20            # opcjonalnie: RELEASE_NOTES="..." ./release.sh 0.1.20 20
```

Skrypt podbija wersję w `pubspec.yaml`, tworzy lokalny commit `chore: release vX.Y.Z` i anotowany tag `v<X.Y.Z>` (opis wydania = treść adnotacji taga), a następnie pushuje commit i tag na `origin` — tag uruchamia workflow **`.github/workflows/release.yml`**, w którym trzy joby budują równolegle artefakty tego samego wydania (osobne nazwy plików, wspólne GitHub Release z opisem z adnotacji taga):

| Job | Platforma | Artefakt |
|---|---|---|
| `release-apk` | ubuntu-latest | **`app-release.apk`** — podpisany release APK (klucz podpisujący odtwarzany z sekretów), po wstępnej analizie statycznej i testach |
| `build-ios` | macos-latest | **`BandSync.ipa`** — `Runner.app` w pakiecie `Payload/`, budowany Flutterem 3.50.3 bez podpisu; dodatkowo workflow **aktualizuje `apps.json`** (źródło SideStore: wersja, build, rozmiar, URL pobrania) i pushuje change na gałąź domyślną |
| `build-windows` | windows-latest | **`BandSync-windows-x64.zip`** — spakowana zawartość katalogu `Release/` po `flutter build windows --release` |

## Ikona aplikacji

Wszystkie ikony platform (Android, iOS, macOS, Web) generowane są z **jednego pliku źródłowego** `app_projekt/assets/icon/app_icon.png` (1024×1024 px, **bez przezroczystości**) przez pakiet `flutter_launcher_icons` (konfiguracja `flutter_launcher_icons:` w `app_projekt/pubspec.yaml`: `android: true`, `ios: true` + `remove_alpha_ios: true`, `macos: {generate: true}`, `web: {generate: true}`).

Android: oprócz klasycznych `mipmap-*/ic_launcher.png` (API < 26) generowana jest **ikona adaptacyjna** (`mipmap-anydpi-v26/ic_launcher.xml`) — ten sam plik źródłowy służy jako `adaptive_icon_background` **i** `adaptive_icon_foreground` (przycinany o 16% do strefy bezpiecznej), dzięki czemu każdy mask launcher (koło, squircle, łza) pokazuje to samo wyśrodkowane odznaczenie. `AndroidManifest.xml` wskazuje `android:icon="@mipmap/ic_launcher"`.

Podmiana ikony na docelowe logo:

1. Zamień `app_projekt/assets/icon/app_icon.png` na nowe logo (1024×1024 px, bez kanału alfa).
2. Odśwież ikony wszystkich platform jednym poleceniem:

   ```bash
   cd app_projekt
   dart run flutter_launcher_icons
   ```

Polecenie nadpisuje ikony w `android/app/src/main/res/` (mipmap-\*), `ios/Runner/Assets.xcassets/AppIcon.appiconset/`, `macos/Runner/Assets.xcassets/AppIcon.appiconset/` oraz `web/icons/` + `web/favicon.png`.

## Licencja

Projekt jest udostępniany na licencji **GNU General Public License v3.0 (GPL-3.0)** — pełny tekst licencji znajduje się w pliku [LICENSE](LICENSE).
