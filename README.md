# Zadanie zakończone

Zaimplementowano wszystkie wymagane poprawki zgodnie z instrukcjami:

## 1. Poprawka jednej instancji bazy Drift
- Usunięto zduplikowany `databaseProvider` z `lib/features/songs/data/providers/song_providers.dart`
- Zaktualizowano importy, aby korzystać z wspólnego `appDatabaseProvider` z `lib/core/database/database_provider.dart`

## 2. Poprawki ekranu Śpiewnika
- Usunięto zduplikowany nagłówek „Śpiewnik” z `HomeScreen`
- Zamieniono wyszukiwanie z lupki na stały baner/pole wyszukiwania na górze ekranu, które filtruje piosenki w locie podczas wpisywania (najpierw dopasowania po tytule i tytule alternatywnym, poniżej po tekście utworu)
- Zamieniono poziomy pasek liter na szachownicę (siatkę) liter przy użyciu `GridView` z dużymi, wygodnymi kafelkami liter
- Naprawiono przycisk „Zmień profil”, aby poprawnie przenosił z powrotem do `ProfileSelectionScreen` przez `GoRouter`

## 3. Widok piosenki (`SongViewerScreen`)
- Stworzono nowy ekran `SongViewerScreen`, który otwiera się po kliknięciu dowolnego utworu
- Zastosowano domyślny ciemny motyw sceniczny (`#0D0D0D` tło, `#EDEDED` tekst, `#FFB74D` akordy) oraz `wakelock_plus`
- Dostosowano widok do aktywnej roli z profilu muzyka:
  - **Wokalista:** czysty tekst podzielony na slajdy/zwrotki bez akordów
  - **Instrumentalista:** wybór zestawu akordów (`chord_sets` z tonacją i kapodastrem), zachowanie **100% białych znaków i spacji** wyłącznie w czcionce **`monospace`**, notatki muzyka oraz 5 trybów rozmiaru czcionki
  - **Perkusista:** duży podgląd tempa (BPM), metrum, struktury utworu oraz notatek

Wszystkie główne funkcjonalności zostały zaimplementowane zgodnie z wymaganiami specyfikacji projektu.