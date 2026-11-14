#!/usr/bin/env bash
# Bygger og installerer Herah Skjerm (appen i menylinjen som sender skjermloggen til Herah).
#   bash mac/install.sh
# Trenger Command Line Tools (swiftc). Appen havner i ~/Applications/Herah Skjerm.app og startes.
set -euo pipefail
cd "$(dirname "$0")"
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Installerer Command Line Tools – kjør skriptet på nytt når det er ferdig."
  xcode-select --install || true
  exit 1
fi
APP="$HOME/Applications/Herah Skjerm.app"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
echo "Bygger …"
xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit -framework ServiceManagement -framework Security \
  -o "$BUILD/HerahSkjerm" HerahSkjerm/main.swift
pkill -x HerahSkjerm 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp HerahSkjerm/Info.plist "$APP/Contents/Info.plist"
cp "$BUILD/HerahSkjerm" "$APP/Contents/MacOS/HerahSkjerm"
codesign --force --sign - "$APP"
echo "✓ Installert i $APP"
echo "  Etter en oppdatering må du kanskje slå tillatelsen under Personvern og sikkerhet → Tilgjengelighet av og på igjen."
open "$APP"
