#!/usr/bin/env bash
#
# release.sh — automatyczne podbijanie wersji BandSync, budowanie artefaktów
# (APK arm64-v8a + niepodpisane IPA) i lokalny commit wydaniowy (bez `git push`).
#
# Użycie:
#   ./release.sh X.Y.Z              np. ./release.sh 0.1.2
#   ./release.sh X.Y.Z BUILD        np. ./release.sh 0.1.2 3
#   ./release.sh X.Y.Z --no-build   pomija kompilację .apk i .ipa
#
# Jeśli nie podano numeru buildu, skrypt odczytuje aktualny numer po znaku
# "+" z app_projekt/pubspec.yaml i zwiększa go o 1.
#
# Kolejność kroków:
#   1. walidacja argumentów (format X.Y.Z, opcjonalnie dodatnia liczba buildu),
#   2. aktualizacja linii `version:` w app_projekt/pubspec.yaml,
#   3. `flutter analyze` i `flutter test` w app_projekt (przerwanie przy
#      pierwszej porażce),
#   4. budowanie (chyba że --no-build): dist/BandSync.apk
#      (--target-platform android-arm64) oraz niepodpisane dist/BandSync.ipa
#      (--no-codesign, gotowe pod AltStore/SideStore),
#   5. aktualizacja apps.json (źródło AltStore/SideStore) — rozmiar .ipa
#      odczytywany automatycznie z dist/BandSync.ipa, jeśli nie podano
#      ręcznie IPA_SIZE,
#   6. lokalny commit: "Wersja <X.Y.Z> (<BUILD>)".
#
# Opcjonalne zmienne otoczenia przy aktualizacji apps.json:
#   IPA_SIZE       rozmiar pliku .ipa w bajtach (domyślnie 15000000; bez
#                  --no-build nadpisywany automatycznie rozmiarem
#                  zbudowanego dist/BandSync.ipa),
#   RELEASE_NOTES  opis zmian wyświetlany w źródle (domyślnie
#                  "Wersja <X.Y.Z> (build <BUILD>)").
#
# Po pomyślnym zakończeniu możesz ręcznie wykonać `git push`
# (np. wpisując `! git push` w Claude Code).

set -euo pipefail

# Ścieżki względem katalogu, w którym znajduje się ten skrypt (korzeń
# repozytorium), niezależnie od miejsca wywołania.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PUBSPEC="$SCRIPT_DIR/app_projekt/pubspec.yaml"
APPS_JSON="$SCRIPT_DIR/apps.json"
APP_DIR="$SCRIPT_DIR/app_projekt"
DIST_DIR="$SCRIPT_DIR/dist"

usage() {
  cat <<'EOF'
Użycie: ./release.sh X.Y.Z [BUILD] [--no-build]

  X.Y.Z       nowy numer wersji, trzy grupy cyfr oddzielone kropkami
              (np. 0.1.2)
  BUILD       (opcjonalnie) dodatnia liczba całkowita — numer buildu;
              jeśli pominięto, aktualny numer po "+" w pubspec.yaml
              zwiększy się o 1
  --no-build  pomija kompilację .apk i .ipa (podbicie wersji, analiza,
              testy i aktualizacja apps.json bez budowania)

Przykłady:
  ./release.sh 0.1.2             # build = obecny + 1, z budowaniem
  ./release.sh 0.1.2 3           # build = 3, z budowaniem
  ./release.sh 0.1.2 --no-build  # bez kompilacji .apk/.ipa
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
NO_BUILD=0

for ARG in "$@"; do
  case "$ARG" in
    --no-build) NO_BUILD=1 ;;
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
if [ "$NO_BUILD" -eq 1 ]; then
  echo "Tryb --no-build: pominięta zostanie kompilacja .apk i .ipa."
fi

# --- 2. Aktualizacja plików wersji (pubspec.yaml) ----------------------------
# Pre-check: odmawiamy podbijania wersji, która już istnieje w apps.json —
# w ten sposób ponowne uruchomienie tego samego wydania nie zostawia
# niezaangażowanych zmian w plikach.
if [ ! -f "$APPS_JSON" ]; then
  echo "Błąd: nie znaleziono pliku $APPS_JSON — nie mogę podbić wersji w źródle AltStore/SideStore." >&2
  exit 1
fi
if python3 - "$APPS_JSON" "$VERSION" "$BUILD" <<'EOF'
import json, sys

path, version, build = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, encoding="utf-8") as f:
    data = json.load(f)
for app in data.get("apps", []):
    for v in app.get("versions", []):
        if v.get("version") == version and str(v.get("buildVersion")) == build:
            sys.exit(0)
sys.exit(1)
EOF
then
  echo "Błąd: wersja ${VERSION} (build ${BUILD}) już istnieje w apps.json — odmawiam podbijania." >&2
  exit 1
fi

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
  echo "Błąd: flutter analyze nie zakończył się sukcesem — porzucam wydanie." >&2
  echo "pubspec.yaml został już zaktualizowany; aby go cofnąć: git checkout -- app_projekt/pubspec.yaml" >&2
  exit 1
fi

echo
echo "Uruchamiam flutter test w $APP_DIR ..."
if ! (cd "$APP_DIR" && flutter test); then
  echo "Błąd: flutter test nie zakończył się sukcesem — porzucam wydanie." >&2
  echo "pubspec.yaml został już zaktualizowany; aby go cofnąć: git checkout -- app_projekt/pubspec.yaml" >&2
  exit 1
fi

# --- 4. Budowanie artefaktów (chyba że --no-build) ---------------------------
IPA_SIZE_MEASURED=""

if [ "$NO_BUILD" -eq 1 ]; then
  echo "Pomijam budowanie artefaktów (--no-build)."
else
  mkdir -p "$DIST_DIR"

  echo "Buduję APK (arm64-v8a) w $APP_DIR ..."
  if ! (cd "$APP_DIR" && flutter build apk --release --target-platform android-arm64); then
    echo "Błąd: flutter build apk nie zakończył się sukcesem — porzucam wydanie." >&2
    echo "pubspec.yaml został już zaktualizowany; aby go cofnąć: git checkout -- app_projekt/pubspec.yaml" >&2
    exit 1
  fi
  APK_SRC="$APP_DIR/build/app/outputs/flutter-apk/app-release.apk"
  if [ ! -f "$APK_SRC" ]; then
    echo "Błąd: po budowie nie znaleziono $APK_SRC." >&2
    exit 1
  fi
  cp "$APK_SRC" "$DIST_DIR/BandSync.apk"
  echo "Zapisano: $DIST_DIR/BandSync.apk"

  echo "Buduję niepodpisane IPA (--no-codesign) w $APP_DIR ..."
  if ! (cd "$APP_DIR" && flutter build ipa --release --no-codesign); then
    echo "Błąd: flutter build ipa nie zakończył się sukcesem — porzucam wydanie." >&2
    echo "pubspec.yaml został już zaktualizowany; aby go cofnąć: git checkout -- app_projekt/pubspec.yaml" >&2
    exit 1
  fi

  IPA_SRC=""
  for CANDIDATE in "$APP_DIR"/build/ios/ipa/*.ipa; do
    if [ -f "$CANDIDATE" ]; then IPA_SRC="$CANDIDATE"; break; fi
  done

  if [ -n "$IPA_SRC" ]; then
    cp "$IPA_SRC" "$DIST_DIR/BandSync.ipa"
  else
    # Brak gotowego .ipa — spakuj Runner.app do Payload/Runner.app.
    RUNNER_APP=""
    for CANDIDATE in \
      "$APP_DIR/build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app" \
      "$APP_DIR/build/ios/iphoneos/Runner.app"; do
      if [ -d "$CANDIDATE" ]; then RUNNER_APP="$CANDIDATE"; break; fi
    done
    if [ -z "$RUNNER_APP" ]; then
      echo "Błąd: po flutter build ipa nie znaleziono *.ipa ani Runner.app." >&2
      exit 1
    fi

    IPA_TMP="$(mktemp -d "${TMPDIR:-/tmp}/bandsync_ipa.XXXXXX")"
    trap 'rm -rf "$IPA_TMP"' EXIT
    mkdir -p "$IPA_TMP/Payload"
    cp -R "$RUNNER_APP" "$IPA_TMP/Payload/Runner.app"
    (cd "$IPA_TMP" && zip -qry "$DIST_DIR/BandSync.ipa" Payload)
    rm -rf "$IPA_TMP"
    trap - EXIT
  fi

  # Rozmiar zbudowanego IPA w bajtach (macOS: stat -f%z, Linux: stat -c%s).
  if [ "$(uname)" = "Darwin" ]; then
    IPA_SIZE_MEASURED="$(stat -f%z "$DIST_DIR/BandSync.ipa")"
  else
    IPA_SIZE_MEASURED="$(stat -c%s "$DIST_DIR/BandSync.ipa")"
  fi
  echo "Zapisano: $DIST_DIR/BandSync.ipa (rozmiar: ${IPA_SIZE_MEASURED} B)"
fi

# --- 5. Aktualizacja apps.json (źródło AltStore/SideStore) -------------------
# Nowa wersja trafia na początek tablicy "versions" (najnowsza jako pierwsza).
# Zmienna otoczenia IPA_SIZE — rozmiar pliku .ipa w bajtach; jeśli nie podano
# jej ręcznie, a IPA zostało zbudowane, używamy zmierzonego rozmiaru
# dist/BandSync.ipa. Domyślnie 15000000 (np. przy --no-build).
IPA_SIZE="${IPA_SIZE:-${IPA_SIZE_MEASURED:-15000000}}"
if ! [[ "$IPA_SIZE" =~ ^[0-9]+$ ]]; then
  echo "Błąd: zmienna otoczenia IPA_SIZE musi być dodatnią liczbą całkowitą (podano: \"$IPA_SIZE\")." >&2
  exit 1
fi

RELEASE_NOTES="${RELEASE_NOTES:-Wersja ${VERSION} (build ${BUILD})}"
RELEASE_NOTES_JSON="$(printf '%s' "$RELEASE_NOTES" | python3 -c '
import json, sys
print(json.dumps(sys.stdin.read()))' 2>/dev/null)" || {
  echo "Błąd: nie można zakodować RELEASE_NOTES jako łańcucha JSON (brak python3?)." >&2
  exit 1
}

# Znacznik czasowy ISO 8601 z lokalnym przesunięciem strefy (np. +01:00).
DATE_ISO="$(date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')"

APPS_BLOCK="{
          \"version\": \"${VERSION}\",
          \"buildVersion\": \"${BUILD}\",
          \"date\": \"${DATE_ISO}\",
          \"localizedDescription\": ${RELEASE_NOTES_JSON},
          \"downloadURL\": \"https://github.com/msterna/BandSync/releases/download/v${VERSION}/BandSync.ipa\",
          \"size\": ${IPA_SIZE}
        }"

TMP_APPS_JSON="$(mktemp "${TMPDIR:-/tmp}/bandsync_apps.XXXXXX")"
trap 'rm -f "$TMP_APPS_JSON"' EXIT
# Blok JSON wędruje przez sys.argv (bez pośredniego parsowania w Pythonie —
# łańcuch jest przekazywany dosłownie, bez interpretacji escapesów).
if ! python3 - "$APPS_JSON" "$TMP_APPS_JSON" "$VERSION" "$BUILD" "$APPS_BLOCK" <<'EOF'
import json, sys

path, out_path, version, build, block = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
new_entry = json.loads(block)
if new_entry["version"] != version or new_entry["buildVersion"] != build:
    sys.exit("błąd wewnętrzny: blok wersji niezgodny z podanymi argumentami")

with open(path, encoding="utf-8") as f:
    data = json.load(f)

apps = data["apps"]
if not apps:
    sys.exit("pusta lista \"apps\" w apps.json")
versions = apps[0]["versions"]
if any(v.get("version") == version and str(v.get("buildVersion")) == build for v in versions):
    sys.exit(f"wersja {version} (build {build}) już istnieje w apps.json — nic nie zmieniam")

versions.insert(0, new_entry)
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=2)
    f.write("\n")
EOF
then
  rm -f "$TMP_APPS_JSON"
  trap - EXIT
  echo "Błąd: aktualizacja $APPS_JSON nie powiodła się — porzucam wydanie." >&2
  echo "pubspec.yaml został już zaktualizowany; aby go cofnąć: git checkout -- app_projekt/pubspec.yaml" >&2
  exit 1
fi

python3 -m json.tool "$TMP_APPS_JSON" >/dev/null 2>&1 || {
  rm -f "$TMP_APPS_JSON"
  trap - EXIT
  echo "Błąd: wygenerowane $APPS_JSON nie jest poprawnym JSON — porzucam wydanie." >&2
  exit 1
}

mv "$TMP_APPS_JSON" "$APPS_JSON"
trap - EXIT
echo "Zaktualizowano: $APPS_JSON -> versions[0] = ${VERSION} (build ${BUILD})"

# --- 6. Lokalny commit (bez git push) ----------------------------------------
cd "$SCRIPT_DIR"
git add app_projekt/pubspec.yaml apps.json .gitignore
git commit -m "Wersja ${VERSION} (${BUILD})"

echo
echo "Gotowe: wydanie ${NEW_VERSION} zostało zapisane lokalnym commit'em."
if [ "$NO_BUILD" -eq 0 ]; then
  echo "Artefakty w dist/:"
  echo "  APK: ${DIST_DIR}/BandSync.apk"
  echo "  IPA: ${DIST_DIR}/BandSync.ipa (rozmiar: ${IPA_SIZE} B)"
fi
echo "Przypomnienie: możesz teraz wykonać ręczny push, np. wpisując w Claude Code:  ! git push"
