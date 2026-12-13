# Zasady projektu Flutter

## Stos technologiczny i architektura
- Używaj nowoczesnego Fluttera 3.x (Material 3) oraz null-safe Dart.
- Stosuj architekturę opartą na funkcjach (feature-first: `lib/features/<nazwa>/data`, `domain`, `presentation`).
- Zarządzanie stanem: używaj `flutter_riverpod` (unikaj przestarzałych wzorców i nadmiernego używania `setState` dla logiki biznesowej).
- Nawigacja: używaj `go_router`.

## Zasady generowania kodu
- Zawsze rozdzielaj logikę biznesową od warstwy UI (widgety powinny być możliwie proste i reużywalne).
- Używaj `const` wszędzie tam, gdzie to możliwe, dla optymalizacji wydajności.
- Po każdej większej zmianie w kodzie uruchom w terminalu `flutter analyze` i `flutter test` oraz napraw wszystkie ostrzeżenia, błędy i testy przed zakończeniem zadania (kryterium przyjęcia: analyze bez uwag, wszystkie testy zielone — stan audytu 13.12.2026: 0 uwag, 61/61 testów).
- Komunikuj się ze mną w języku polskim, ale nazwy zmiennych, klas i komentarze w kodzie pisz po angielsku.
- W przypadku zapytań Drift używaj składni `(db.select(t)..where(...)).get()` oraz `isIn(...)` zamiast `contains(...)`.
- W przypadku Riverpod używaj `AsyncValue` z metodą `.when(data: ..., loading: ..., error: ...)` zamiast `AsyncSnapshot`.

## Riverpod 3.5
- W Riverpod 3.5 nie używamy `StateProvider` ani `.valueOrNull` — używamy `NotifierProvider` oraz `.value` / `.when(...)`.

## Zasady domenowe (BandSync)
- Nigdy nie przeliczaj akordów ani tonacji przy transpozycji — wartość −12..+12 półtonów (`InstrumentalistView`, klucz `transposition_<songId>_<profileId>`) jest wyłącznie informacyjna dla ustawienia Transpose w instrumencie; akordy i tonacja są zawsze wyświetlane w oryginalnym zapisie z bazy.
- Interfejs musi pozostawać w pełni po polsku — brak znaków cyrylicy (pilnuje tego `test/localization_audit_test.dart`); nowe łańcuchy UI zawsze po polsku.

## Ochrona kontekstu (Claude Code)
- Nigdy nie czytaj plików generowanych (`*.g.dart`, `*.freezed.dart`) ani zawartości katalogów `build/`, `.dart_tool/`.
- Przy czytaniu dużych plików źródłowych (>300 linii) zawsze używaj parametrów `offset` i `limit` (maksymalnie 250 linii na raz).
- Przy poleceniach `Bash` ograniczaj długie logi (np. `| tail -n 50`).
- Nigdy nie przeszukuj ani nie czytaj zawartości katalogu `tmp_pptx_inspect/` (przejściowa paczka robocza z rozpakowanymi plikami PPTX — audyt kodu tego nie wymaga).
- Nigdy nie wykonuj `git push` bez wyraźnego polecenia użytkownika — tylko lokalne commity.
