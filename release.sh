#!/usr/bin/env bash
#
# release.sh — automatyczne podbijanie wersji BandSync i lokalny commit
# wydaniowy (bez `git push`).
#
# Użycie:
#   ./release.sh X.Y.Z          np. ./release.sh 0.1.2
#   ./release.sh X.Y.Z BUILD    np. ./release.sh 0.1.2 3
#
# Jeśli nie podano numeru buildu, skrypt odczytuje aktualny numer po znaku
# "+" z app_projekt/pubspec.yaml i zwiększa go o 1.
#
# Kolejność kroków:
#   1. walidacja argumenu (format X.Y.Z, opcjonalnie dodatnia liczba buildu),
#   2. aktualizacja linii `version:` w app_projekt/pubspec.yaml,
#   3. `flutter analyze` i `flutter test` w app_projekt (przerwanie przy
#      pierwszej porażce),
#   4. lokalny commit: "Wersja <X.Y.Z> (<BUILD>)".
#
# Po pomyślnym zakończeniu możesz ręcznie wykonać `git push`
# (np. wpisując `! git push` w Claude Code).

set -euo pipefail

# Ścieżki względem katalogu, w którym znajduje się ten skrypt (korzeń
# repozytorium), niezależnie od miejsca wywołania.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PUBSPEC="$SCRIPT_DIR/app_projekt/pubspec.yaml"
APP_DIR="$SCRIPT_DIR/app_projekt"

usage() {
  cat <<'EOF'
Użycie: ./release.sh X.Y.Z [BUILD]

  X.Y.Z    nowy numer wersji, trzy grupy cyfr oddzielone kropkami
           (np. 0.1.2)
  BUILD    (opcjonalnie) dodatnia liczba całkowita — numer buildu;
           jeśli pominięto, aktualny numer po "+" w pubspec.yaml
           zwiększy się o 1

Przykłady:
  ./release.sh 0.1.2        # build = obecny + 1
  ./release.sh 0.1.2 3      # build = 3
EOF
}

fail() {
  echo "Błąd: $1" >&2
  echo >&2
  usage
  exit 1
}

# --- 1. Walidacja argumentów ------------------------------------------------
[ "$#" -ge 1 ] || { echo "Błąd: podaj nowy numer wersji." >&2; echo >&2; usage; exit 1; }

VERSION="$1"
BUILD="${2:-}"

# Format X.Y.Z: dokładnie trzy grupy cyfr oddzielone kropkami.
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  fail "numer wersji musi mieć format X.Y.Z (podano: \"$VERSION\")."
fi

if [ -n "$BUILD" ]; then
  if ! [[ "$BUILD" =~ ^[0-9]+$ ]]; then
    fail "numer buildu musi być dodatnią liczbą całkowitą (podano: \"$BUILD\")."
  fi
else
  # Brak jawnego buildu: odczytaj aktualny numer po "+" i dodaj 1.
  if [ ! -f "$PUBSPEC" ]; then
    echo "Błąd: nie znaleziono pliku $PUBSPEC." >&2
    exit 1
  fi
  CURRENT_BUILD="$(sed -nE 's/^version: [0-9]+\.[0-9]+\.[0-9]+\+([0-9]+)$/\1/p' "$PUBSPEC" | head -n 1)"
  if [ -z "$CURRENT_BUILD" ]; then
    fail "nie znaleziono numeru buildu po znaku \"+\" w $PUBSPEC — podaj go jawnie (np. ./release.sh $VERSION 1)."
  fi
  BUILD=$((CURRENT_BUILD + 1))
fi

echo "Podbijam wersję do: $VERSION (build: $BUILD)"

# --- 2. Aktualizacja pubspec.yaml (sed kompatybilny z macOS/BSD) ------------
NEW_VERSION="${VERSION}+${BUILD}"

if ! grep -qE '^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9]+)?$' "$PUBSPEC"; then
  echo "Błąd: linia version: w $PUBSPEC nie ma oczekiwanego formatu (X.Y.Z lub X.Y.Z+BUILD)." >&2
  exit 1
fi

TMP_PUBSPEC="$(mktemp "${TMPDIR:-/tmp}/bandsync_pubspec.XXXXXX")"
trap 'rm -f "$TMP_PUBSPEC"' EXIT
sed -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9]+)?$/version: ${NEW_VERSION}/" "$PUBSPEC" > "$TMP_PUBSPEC"
mv "$TMP_PUBSPEC" "$PUBSPEC"
trap - EXIT
echo "Zaktualizowano: $PUBSPEC -> version: ${NEW_VERSION}"

# --- 3. Analiza i testy (przerwanie przy pierwszej porażce) ------------------
echo
echo "Uruchamiam flutter analyze w $APP_DIR ..."
if ! (cd "$APP_DIR" && flutter analyze); then
  echo
  echo "Błąd: flutter analyze nie zakończył się sukcesem — porzucam wydanie." >&2
  exit 1
fi

echo
echo "Uruchamiam flutter test w $APP_DIR ..."
if ! (cd "$APP_DIR" && flutter test); then
  echo
  echo "Błąd: flutter test nie zakończył się sukcesem — porzucam wydanie." >&2
  exit 1
fi

# --- 4. Lokalny commit (bez git push) ----------------------------------------
cd "$SCRIPT_DIR"
git add app_projekt/pubspec.yaml
git commit -m "Wersja ${VERSION} (${BUILD})"

echo
echo "Gotowe: wydanie ${NEW_VERSION} zostało zapisane lokalnym commit'em."
echo "Przypomnienie: możesz teraz wykonać ręczny push, np. wpisując w Claude Code:  ! git push"
