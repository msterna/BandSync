#!/usr/bin/env bash
#
# release.sh — podbijanie wersji BandSync: aktualizacja app_projekt/pubspec.yaml,
# lokalny commit i anotowany tag v<X.Y.Z> (z RELEASE_NOTES), a następnie push
# commitu i taga na origin — co uruchamia pipeline GitHub Actions budujący
# podpisane APK i publikujący je jako GitHub Release.
#
# Użycie:
#   ./release.sh X.Y.Z              np. ./release.sh 0.1.2
#   ./release.sh X.Y.Z BUILD        np. ./release.sh 0.1.2 3
#   RELEASE_NOTES="..." ./release.sh X.Y.Z [BUILD]
#
# Jeśli nie podano numeru buildu, skrypt odczytuje aktualny numer po znaku
# "+" z app_projekt/pubspec.yaml i zwiększa go o 1.
#
# Kolejność kroków:
#   1. walidacja argumentów (format X.Y.Z, opcjonalnie dodatnia liczba buildu),
#   2. sprawdzenie, że tag v<X.Y.Z> nie istnieje już (ochrona przed
#      ponownym uruchomieniem tego samego wydania),
#   3. aktualizacja linii `version:` w app_projekt/pubspec.yaml,
#   4. lokalny commit: "chore: release v<X.Y.Z>",
#   5. anotowany tag v<X.Y.Z> — komunikat: wartość RELEASE_NOTES
#      (domyślnie "Wersja <X.Y.Z> (build <BUILD>)"),
#   6. push commitu i taga na origin (`git push && git push origin v<X.Y.Z>`)
#      — uruchamia workflow .github/workflows/release.yml, który buduje
#      podpisane APK i publikuje GitHub Release (opis = adnotacja taga).

set -euo pipefail

git pull --rebase origin main

# Ścieżki względem katalogu, w którym znajduje się ten skrypt (korzeń
# repozytorium), niezależnie od miejsca wywołania.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PUBSPEC="$SCRIPT_DIR/app_projekt/pubspec.yaml"

usage() {
  cat <<'EOF'
Użycie: ./release.sh X.Y.Z [BUILD]

  X.Y.Z       nowy numer wersji, trzy grupy cyfr oddzielone kropkami
              (np. 0.1.2)
  BUILD       (opcjonalnie) dodatnia liczba całkowita — numer buildu;
              jeśli pominięto, aktualny numer po "+" w pubspec.yaml
              zwiększy się o 1

Zmienna otoczenia:
  RELEASE_NOTES   opis zmian — trafia do adnotacji taga v<X.Y.Z> i staje
                  się opisem GitHub Release (domyślnie:
                  "Wersja <X.Y.Z> (build <BUILD>)")

Przykłady:
  ./release.sh 0.1.2             # build = obecny + 1
  ./release.sh 0.1.2 3           # build = 3
  RELEASE_NOTES="Poprawki błędów" ./release.sh 0.1.2

Po pomyślnym zakończeniu commit i tag są wypychane na origin —
GitHub Actions buduje podpisane APK i publikuje GitHub Release.
EOF
}

fail() {
  echo "Błąd: $1" >&2
  echo >&2
  usage
  exit 1
}

# --- 1. Walidacja argumentów ------------------------------------------------
VERSION=""
BUILD=""

for ARG in "$@"; do
  case "$ARG" in
    --no-build)
      fail "flaga --no-build nie jest już potrzebna — skrypt nie buduje lokalnie (APK buduje GitHub Actions)."
      ;;
    *)
      if [ -z "$VERSION" ]; then
        VERSION="$ARG"
      elif [ -z "$BUILD" ]; then
        BUILD="$ARG"
      else
        fail "za dużo argumentów (\"$ARG\")."
      fi
      ;;
  esac
done

[ -n "$VERSION" ] || { echo "Błąd: podaj nowy numer wersji." >&2; echo >&2; usage; exit 1; }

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

# --- 2. Sprawdzenie, że tag nie istnieje już ---------------------------------
if git -C "$SCRIPT_DIR" rev-parse -q --verify "refs/tags/v${VERSION}" >/dev/null 2>&1; then
  echo "Błąd: tag v${VERSION} już istnieje — to wydanie zostało prawdopodobnie już utworzone." >&2
  echo "Jeśli push został przerwany, dokończ go ręcznie:" >&2
  echo "  git -C \"$SCRIPT_DIR\" push && git -C \"$SCRIPT_DIR\" push origin v${VERSION}" >&2
  exit 1
fi

# --- 3. Aktualizacja pubspec.yaml --------------------------------------------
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

# --- 4. Lokalny commit ---------------------------------------------------------
cd "$SCRIPT_DIR"
git add app_projekt/pubspec.yaml
git commit -m "chore: release v${VERSION}"

# --- 5. Anotowany tag -----------------------------------------------------------
TAG_MESSAGE="${RELEASE_NOTES:-Wersja ${VERSION} (build ${BUILD})}"
git tag -a "v${VERSION}" -m "$TAG_MESSAGE"
echo "Utworzono anotowany tag: v${VERSION}"

# --- 6. Push na origin (uruchamia GitHub Actions) -------------------------------
echo "Wypycham commit i tag v${VERSION} na origin ..."
if ! git push; then
  echo "Błąd: git push nie powiódł się." >&2
  echo "Commit i tag istnieją lokalnie — dokończ ręcznie:" >&2
  echo "  git push && git push origin v${VERSION}" >&2
  exit 1
fi
if ! git push origin "v${VERSION}"; then
  echo "Błąd: push taga nie powiódł się." >&2
  echo "Dokończ ręcznie: git push origin v${VERSION}" >&2
  exit 1
fi

echo
echo "Gotowe: wydanie ${NEW_VERSION} — commit i tag v${VERSION} wypchnięte na origin."
echo "GitHub Actions zbuduje podpisane APK i opublikuje GitHub Release (opis: adnotacja taga)."
