#!/bin/bash
# Testbygge av Hover Cat: eget bundle-id, eget programnamn (HoverCatTest), tyst video (mute=1)
# och en egen samling i /tmp/hovercat-test. Rör inte den installerade appen eller dess samling.
# Bygget kör provkörningen i verktyg/Provkorning.swift och avslutar sig självt.
# Kör: bash verktyg/testbygge.sh && open "/tmp/hovercat-test/Hover Cat Test.app"
set -euo pipefail
cd "$(dirname "$0")/.."
UT=/tmp/hovercat-test
APP="$UT/Hover Cat Test.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
sed -e 's#<string>se.johanwallen.hovercat</string>#<string>se.johanwallen.hovercat.test</string>#' \
    -e 's#<string>HoverCat</string>#<string>HoverCatTest</string>#' \
    -e 's#<string>Hover Cat</string>#<string>Hover Cat Test</string>#g' Info.plist > "$APP/Contents/Info.plist"
cp -R web ramar "$APP/Contents/Resources/"
rm -f "$APP/Contents/Resources/web/samling-prov.html"
swiftc -O -D TESTBYGGE *.swift verktyg/Provkorning.swift -o "$APP/Contents/MacOS/HoverCatTest" -framework Cocoa -framework WebKit
codesign --force --deep --sign - "$APP" 2>/dev/null
echo "KLART: $APP"
