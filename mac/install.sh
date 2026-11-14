#!/usr/bin/env bash
# Bygger og installerer Jonas (appen i menylinjen som sender skjermloggen til Herah).
#   bash mac/install.sh
# Trenger Command Line Tools (swiftc). Appen havner i ~/Applications/Jonas.app og startes.
set -euo pipefail
cd "$(dirname "$0")"
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Installerer Command Line Tools – kjør skriptet på nytt når det er ferdig."
  xcode-select --install || true
  exit 1
fi
APP="$HOME/Applications/Jonas.app"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
# Bygger med én SDK. Feilen havner i $BUILD/feil.txt.
build() {
  xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" -sdk "$1" \
    -framework AppKit -framework ServiceManagement -framework Security \
    -o "$BUILD/Jonas" Jonas/main.swift 2> "$BUILD/feil.txt"
}
echo "Bygger …"
SDK="$(xcrun --show-sdk-path)"
if ! build "$SDK"; then
  # Halvveis oppdaterte Command Line Tools: en ny SDK, men den gamle kompilatoren. Prøv de andre SDK-ene (nyeste først).
  if grep -q "not supported by the compiler" "$BUILD/feil.txt"; then
    echo "Kompilatoren passer ikke med $(basename "$(cd "$SDK" && pwd -P)"). Prøver en eldre SDK …"
    built=""
    for other in $(ls -1dr "$(dirname "$SDK")"/MacOSX[0-9]*.sdk 2>/dev/null); do
      [ "$other" -ef "$SDK" ] && continue
      echo "  $(basename "$other") …"
      if build "$other"; then built=1; echo "  ✓ bygget med $(basename "$other")"; break; fi
    done
    if [ -z "$built" ]; then
      cat "$BUILD/feil.txt"
      echo
      echo "✗ Ingen SDK passet med kompilatoren. Oppdater Command Line Tools:"
      echo "  Systeminnstillinger → Generelt → Programvareoppdatering, eller: softwareupdate --list"
      exit 1
    fi
  else
    cat "$BUILD/feil.txt"
    echo "✗ Byggingen feilet. Kopier alt over og send det til Claude."
    exit 1
  fi
fi
pkill -x Jonas 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Jonas/Info.plist "$APP/Contents/Info.plist"
cp "$BUILD/Jonas" "$APP/Contents/MacOS/Jonas"
codesign --force --sign - "$APP"
echo "✓ Installert i $APP"
echo "  Etter en oppdatering må du kanskje slå tillatelsen under Personvern og sikkerhet → Tilgjengelighet av og på igjen."
open "$APP"
