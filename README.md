# BandSync — Prompter Sceniczny i Synchronizator Zespołu

**BandSync** to aplikacja Flutter dla zespołów muzycznych: sceniczny podgląd tekstu i akordów (prompter) z osobnym układem widoku dla każdej roli muzyka, śpiewnik z wyszukiwarką pełnotekstową oraz synchronizacja ustaw i notatek przez lokalną sieć Wi-Fi (bez internetu i chmury).

Pełna specyfikacja funkcjonalna: [SPECYFIKACJA.md](SPECYFIKACJA.md).

## Kluczowe funkcje

- **Widok zależny od roli profilu muzyka:**
  - **Wokalista** — tryb slajdowy bez `AppBar`, skalowanie tekstu w 2D (`AUTO`) w czasie rzeczywistym i 6 stref dotyku (1. slajd, czarny ekran, powrót do Śpiewnika, poprzedni/następny slajd, LongPress → edytor).
  - **Instrumentalista** — 3 przesuwane karty `Tekst ← Akordy → Notatki` ze startem na karcie środkowej; przełączniki widoczności `Tonacja`/`Capo`/zakładek per profil.
  - **Perkusista** — 3 karty `Tekst ← Metronom → Notatki` z dużym odczytem BPM, metrum i lampką pulsującą w tempie.
- **Śpiewnik:** zwijany `AppBar`, wyszukiwarka 2-stopniowa (tytuły/alternatywy/tagi → treść) z podglądem trafionej linijki tekstu, szachownica liter i boczny pasek szybkiego przewijania ze skokiem `#` do tagów.
- **Wiele zestawów akordów na utwór** z przypisaniem domyślnego zestawu do profili; brak transpozycji; 100% zachowanie białych znaków w czcionce `monospace`.
- **Sieć Wi-Fi (Master/Klient):** serwer na `shelf_web_socket` z rozgłoszeniem mDNS (`bonsoir`), klient z historią zapisanych serwerów, śledzenie na żywo (utwór i slajd) oraz dwukierunkowa synchronizacja lokalnej bazy SQLite z ekranem diff dla konfliktów.
- **Edytor i import:** tytuły alternatywne, tagi, notatki per profil, import `.pptx`/`.ppsx`, ZIP `.txt` (format Funtownika) i `.json`.
- **Wiele profili muzyków** na jednym instrumencie (np. „Gitara 1”, „Gitara 2”), każdy ze własnymi notatkami i przełącznikami widoku.

## Stack technologiczny

| Warstwa | Technologia |
|---|---|
| Framework | Flutter 3.x, Material 3, Dart (null-safe) |
| Architektura | feature-first (`features/<nazwa>/{data,domain,presentation}`) |
| Stan | `flutter_riverpod` 3.5 (`NotifierProvider` + `AsyncValue.when`) |
| Nawigacja | `go_router` |
| Baza danych | `drift` (SQLite), schemat **v3**; na Web przez WASM (`sqlite3_wasm`, worker `drift_worker.js`) |
| Sieć | `shelf` + `shelf_web_socket` (Master), `bonsoir` (mDNS `_bandsync._tcp`), `web_socket_channel` |
| Pozostałe | `wakelock_plus`, `file_picker`, `archive`, `xml`, `uuid`, `freezed`, `shared_preferences` |

## Struktura projektu

```
app-projekt/
├── SPECYFIKACJA.md          # pełna specyfikacja funkcjonalna
├── README.md
└── app_projekt/
    ├── lib/
    │   ├── core/             # baza danych (Drift v3), motywy, usługi, stałe
    │   ├── shared/           # wspólne widgety
    │   └── features/         # songs, song_viewer, song_editor,
    │                         # musician_profiles, network, settings, backup, import
    ├── web/                  # support Web: drift_worker.js + sqlite3.wasm
    └── pubspec.yaml
```

## Uruchomienie

```bash
cd app_projekt
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # generowanie kodu Drift/freezed
flutter run            # lub: flutter run -d chrome (Web)
```

Szybki test statyczny:

```bash
flutter analyze
```

Wymagany Flutter 3.x; do pracy sieciowej urządzenia muszą znajdować się w tej samej sieci Wi-Fi (na macOS/iOS zezwól na mDNS/Bonjour).