# Zasady projektu Flutter

## Stos technologiczny i architektura
- Używaj nowoczesnego Fluttera 3.x (Material 3) oraz null-safe Dart.
- Stosuj architekturę opartą na funkcjach (feature-first: `lib/features/<nazwa>/data`, `domain`, `presentation`).
- Zarządzanie stanem: używaj `flutter_riverpod` (unikaj przestarzałych wzorców i nadmiernego używania `setState` dla logiki biznesowej).
- Nawigacja: używaj `go_router`.

## Zasady generowania kodu
- Zawsze rozdzielaj logikę biznesową od warstwy UI (widgety powinny być możliwie proste i reużywalne).
- Używaj `const` wszędzie tam, gdzie to możliwe, dla optymalizacji wydajności.
- Po każdej większej zmianie w kodzie uruchom w terminalu `flutter analyze` i napraw wszystkie ostrzeżenia oraz błędy przed zakończeniem zadania.
- Komunikuj się ze mną w języku polskim, ale nazwy zmiennych, klas i komentarze w kodzie pisz po angielsku.
- W przypadku zapytań Drift używaj składni `(db.select(t)..where(...)).get()` oraz `isIn(...)` zamiast `contains(...)`.
- W przypadku Riverpod używaj `AsyncValue` z metodą `.when(data: ..., loading: ..., error: ...)` zamiast `AsyncSnapshot`.

## Riverpod 3.5
- W Riverpod 3.5 nie używamy `StateProvider` ani `.valueOrNull` — używamy `NotifierProvider` oraz `.value` / `.when(...)`.

## Ochrona kontekstu (Claude Code)
- Nigdy nie czytaj plików generowanych (`*.g.dart`, `*.freezed.dart`) ani zawartości katalogów `build/`, `.dart_tool/`.
- Przy czytaniu dużych plików źródłowych (>300 linii) zawsze używaj parametrów `offset` i `limit` (maksymalnie 250 linii na raz).
- Przy poleceniach `Bash` ograniczaj długie logi (np. `| tail -n 50`).
