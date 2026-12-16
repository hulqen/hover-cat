#!/bin/bash
# Kompilerar logikfilerna (utan gränssnittet) tillsammans med testerna och kör dem.
# Logikfiler som inte finns än hoppas över.
set -euo pipefail
cd "$(dirname "$0")/.."

LOGIK=()
for f in Lankar.swift Geometri.swift Bokmarken.swift Ramar.swift Resurser.swift Installningar.swift Vakter.swift Volym.swift; do
  [ -f "$f" ] && LOGIK+=("$f")
done

BIN="$(mktemp -d)/hc-tester"
swiftc ${LOGIK[@]+"${LOGIK[@]}"} tester/*.swift -o "$BIN"
"$BIN"
