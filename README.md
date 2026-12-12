# BandSync — Prompter Sceniczny i Synchronizator Zespołu

**BandSync** to aplikacja Flutter dla zespołów muzycznych: sceniczny podgląd tekstu i akordów (prompter) z osobnym układem widoku dla każdej roli muzyka, śpiewnik z wyszukiwarką pełnotekstową oraz synchronizacja ustaw i notatek przez lokalną sieć Wi-Fi (bez internetu i chmury).

Pełna specyfikacja funkcjonalna: [SPECYFIKACJA.md](SPECYFIKACJA.md).

## Kluczowe funkcje

### Widok zależny od roli profilu muzyka (6 ról)

| Rola | Dedykowany układ |
|---|---|
| **Gitara** (`GuitaristView`) | 3 przesuwane karty **`Tekst ← Akordy → Notatki`** ze startem na karcie środkowej; karta Akordy pokazuje **oryginalną `Tonację`** oraz **`Capo`** z domyślnego zestawu akordów profilu — **bez transpozycji wcale**. |
| **Instrument** (`InstrumentalistView` — także inne role instrumentalne: Gitara basowa, Pianino, Klawisz…) | Te same 3 karty, ale **bez Capo**: oryginalna `Tonacja` + **kontrolka transpozycji −12..+12 półtonów** (`−1` / `+1`, klik w odczyt resetuje do 0) — wartość **informacyjna** dla ustawienia Transpose w instrumencie (akordy i tonacja zawsze w oryginalnym zapisie), trwale zapisana per `songId` + `profileId`, nieaktywna przy globalnej blokadzie scenicznej. |
| **Perkusja** | 3 karty **`Tekst ← Metronom → Notatki`**: duży odczyt **BPM** i **metrum**, lampka pulsująca w tempie (akcent na 1. bicie), sceniczny START/STOP, szybkie przyciski tempa (±1/±5) i opcja **auto-startu** metronomu per utwór. |
| **Realizator** (`SoundEngineerView`) | Pojedynczy ekran **bez** dolnego paska zakładek: duży tytuł utworu + sekcja **notatek realizatora** per utwór i profil, edycja przez `LongPress` lub dyskretną ikonkę edycji. |
| **Skrzypce** (`ViolinistView`) | 3 karty **`Tekst ← Tytuł → Notatki`** — zoptymalizowane pod słaby wzrok: karta Tytuł bez akordów, na górze duża **`Tonacja`**, niżej tytuł utworu **każde słowo w osobnej linii**, skalowany 2D `AUTO` tak, że najdłuższe słowo wypełnia szerokość karty. |
| **Wokal** | Tryb slajdowy **bez `AppBar`** — po slajdzie (separator `---`), skalowanie tekstu **2D `AUTO`** w czasie rzeczywistym, proporcjonalna siatka **5 stref dotyku** `1/4 \| 1/2 \| 1/4` (góra: powrót do Śpiewnika / skok na 1. slajd, środek: poprzedni/następny slajd + LongPress → edytor, dół: **Czarny Ekran**), licznik `Slajd X / Y`. |

> **Kompatybilność wsteczna:** starsze bazy danych i payloady sieciowe mogą wciąż zawierać poprzednie nazwy ról („Gitarzysta”, „Instrumentalista”, „Perkusista”, „Wokalista”) — aplikacja normalizuje je automatycznie (helper `MusicianRole.displayName`), a wszystkie predykaty rozpoznawania ról akceptują obie formy, więc migracja nie jest potrzebna.

### Per-profilowe przełączniki widoku i tryb poziomy

- **Przełączniki widoczności widoku piosenki per profil** (zapis w `SharedPreferences`, klucz `profile_<nazwa>_<profileId>`, domyślnie włączone); ekran Ustawień pokazuje wyłącznie przełączniki dotyczące roli aktywnego profilu (`viewSettingsForRole`):

  | Rola | Przełączniki |
  |---|---|
  | `Gitara` | `Tonacja`, `Capo`, dolny pasek zakładek |
  | `Instrument` (i inne role instrumentalne) | `Tonacja`, `Transpozycja`, dolny pasek zakładek |
  | `Perkusja` | dolny pasek zakładek |
  | `Realizator` | brak |
  | `Skrzypce` | `Tonacja`, dolny pasek zakładek |
  | `Wokal` | brak |

- **Dolny pasek zakładek** (`PageTabBar`) przełącza karty kliknięciem etykiety (po jego ukryciu — wyłącznie przeciąganie); działa też na myszy/trackpadzie/stylusie.
- **Tryb poziomy (Landscape) / Dynamic Island:** w poziomie wcięcie boczne jest asymetryczne (~59 px po stronie Dynamic Island, ~20 px po przeciwnej) — cała zawartość widoków scenicznych (tekst, akordy, nagłówki `Tonacja`/`Capo`/`Transpozycja`, przyciski i dolny pasek zakładek) jest obejmowana przez `SafeArea` (margines lewy i prawy oraz dolny), niezależnie od strony wyspy; dopasowanie czcionki **`AUTO`** (2D binary search `TextPainter`) mierzy przestrzeń **wewnątrz** `SafeArea`, nigdy pełny `MediaQuery.size` sprzed niej. Wyjątek: Wokal — siatka stref dotyku pokrywa cały ekran, a treść slajdu, licznik i ikonka czcionki mają własne `SafeArea`.
- **Śpiewnik:** zwijany `AppBar`, wyszukiwarka 2-stopniowa (tytuły/alternatywy/tagi → treść) z podglądem trafionej linijki tekstu, szachownica liter i boczny pasek szybkiego przewijania ze skokiem `#` do tagów.
- **Wiele zestawów akordów na utwór** z przypisaniem domyślnego zestawu do profili; 100% zachowanie białych znaków w czcionce `monospace`; transpozycja ma charakter wyłącznie informacyjny (nigdy nie przelicza akordów ani tonacji).
- **Sieć Wi-Fi (Master/Klient):** serwer na `shelf_web_socket` z rozgłoszeniem mDNS (`bonsoir`), klient z historią zapisanych serwerów, śledzenie na żywo (utwór i slajd) oraz dwukierunkowa synchronizacja lokalnej bazy SQLite z ekranem diff dla konfliktów i inteligentnym łączeniem profili.
- **Inteligentne łączenie profili z Masterem (anty-duplikat):** Klient przy `auth_request` zgłasza swój aktywny profil; Master wyszukuje w swojej bazie profil o tej samej **nazwie** (case-insensitive, `trim()`) i **znormalizowanej roli** (`MusicianRole.displayName` — akceptuje też nazwy legacy typu „Gitarzysta”) pod **innym `profileId`** i po autoryzacji wysyła podpowiedź `profile_match`. Klient (po świeżej instalacji ma nowo wygenerowany UUID) dostaje dialog: **„Połącz z istniejącym”** — przejmuje UUID, notatki i domyślne akordy profilu Mastera (`mergeProfileInto`: notatki przepinane per utwór z priorytetem nowszego `updatedAt`, `relinkProfilePrefs` przenosi per-profilowe ustawienia, tymczasowy duplikat znika z bazy, `active_profile_id` wskazuje profil Mastera, natychmiastowa re-synchronizacja) — albo **„Użyj jako nowy profil”** — oba profile pozostają osobne. Decyzja jest pamiętana per serwer (`host:port → profileId`/znacznik odmowy w `SharedPreferences`), więc kolejne połączenia scalają profil automatycznie lub już bez okna; do momentu decyzji niepołączony profil jest wyłączany z uploadu snapshotu (`withoutProfile`), więc baza Mastera nie jest zaśmiecana duplikatem.
- **Edytor i import:** tytuły alternatywne, tagi, notatki per profil, import `.pptx`/`.ppsx`, ZIP `.txt` (format Funtownika) i `.json`.
- **Wiele profili muzyków** na jednym instrumencie (np. „Gitara 1”, „Gitara 2”), każdy ze własnymi notatkami i przełącznikami widoku.

## Stack technologiczny

| Warstwa | Technologia |
|---|---|
| Framework | Flutter 3.x, Material 3, Dart (null-safe); widgety MUI z pakietu `material_ui` (`package:material_ui/material_ui.dart` zamiast `flutter/material.dart`) |
| Architektura | feature-first (`features/<nazwa>/{data,domain,presentation}`) |
| Stan | `flutter_riverpod` 3.5 (`NotifierProvider` + `AsyncValue.when`) |
| Nawigacja | `go_router` |
| Baza danych | `drift` (SQLite), schemat **v3**; na Web przez WASM (`sqlite3_wasm`, worker `drift_worker.js`) |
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

Weryfikacja (kryterium przyjęcia zmian):

```bash
flutter analyze        # bez ostrzeżeń i błędów
flutter test           # wszystkie testy widgetowe i jednostkowe
```

Wymagany Flutter 3.x (Dart ^3.14); do pracy sieciowej urządzenia muszą znajdować się w tej samej sieci Wi-Fi (na macOS/iOS zezwól na mDNS/Bonjour).

## Ikona aplikacji

Wszystkie ikony platform (Android, iOS, macOS, Web) generowane są z **jednego pliku źródłowego** `app_projekt/assets/icon/app_icon.png` (1024×1024 px, **bez przezroczystości**) przez pakiet `flutter_launcher_icons` (konfiguracja `flutter_launcher_icons:` w `app_projekt/pubspec.yaml`: `android: true`, `ios: true` + `remove_alpha_ios: true`, `macos: {generate: true}`, `web: {generate: true}`). Obecny plik to ikona zastępcza — złota fala dźwiękowa na tle `#ADC5E8`.

Podmiana ikony na docelowe logo:

1. Zamień `app_projekt/assets/icon/app_icon.png` na nowe logo (1024×1024 px, bez kanału alfa).
2. Odśwież ikony wszystkich platform jednym poleceniem:

   ```bash
   cd app_projekt
   dart run flutter_launcher_icons
   ```

Polecenie nadpisuje ikony w `android/app/src/main/res/` (mipmap-\*), `ios/Runner/Assets.xcassets/AppIcon.appiconset/`, `macos/Runner/Assets.xcassets/AppIcon.appiconset/` oraz `web/icons/` + `web/favicon.png`.
