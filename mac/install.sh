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
echo "Bygger …"
xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit -framework ServiceManagement -framework Security \
  -o "$BUILD/Jonas" Jonas/main.swift
pkill -x Jonas 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Jonas/Info.plist "$APP/Contents/Info.plist"
cp "$BUILD/Jonas" "$APP/Contents/MacOS/Jonas"
codesign --force --sign - "$APP"
echo "✓ Installert i $APP"
echo "  Etter en oppdatering må du kanskje slå tillatelsen under Personvern og sikkerhet → Tilgjengelighet av og på igjen."
open "$APP"
