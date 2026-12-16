#!/bin/bash
# Bygger Hover Cat.app och installerar den i ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swiftc >/dev/null 2>&1 || ! swiftc --version >/dev/null 2>&1; then
  echo "FEL: swiftc saknas. Installera Command Line Tools med: xcode-select --install"
  exit 1
fi

APP="Hover Cat.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"

# Ikon: gör AppIcon.icns av AppIcon.png (1024×1024) i alla storlekar macOS vill ha.
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Ramarna och webbsidans skript och stilar läses av appen via hcres://app/ (Resurser.swift).
cp -R web ramar "$APP/Contents/Resources/"
rm -f "$APP/Contents/Resources/web/samling-prov.html"   # provsidan körs bara i webbläsaren

swiftc -O *.swift -o "$APP/Contents/MacOS/HoverCat" -framework Cocoa -framework WebKit

# Lokal ad hoc-signering (ingen Apple-identitet behövs, appen lämnar aldrig din Mac)
codesign --force --deep --sign - "$APP"

if [[ "${1:-}" == "--bara-bygg" ]]; then exit 0; fi

# Stäng en ev. körande version (även gamla Flytruta) och installera i ~/Applications,
# så att Spotlight och Launchpad hittar appen.
pkill -x HoverCat 2>/dev/null || true
pkill -x Flytruta 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/$APP" "$HOME/Applications/Flytruta.app"
ditto "$APP" "$HOME/Applications/$APP"
rm -rf Flytruta.app

echo "KLART: $HOME/Applications/$APP"
open "$HOME/Applications/$APP"
