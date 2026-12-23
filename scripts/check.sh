#!/bin/bash
# Prüft alles, in etwa einer halben Minute: Regel-Tests, Bedienung, Sandbox, Speicher, Speicherlecks, Rechenzeit.
# Während der Bedienprüfung nimmt die Testfassung kurz die Tastatur an.
set -u
cd "$(dirname "$0")/.."
BUDGET_MB=30
FAIL=0
ok() { echo "ok     $1"; }
bad() { echo "FEHLER $1"; FAIL=1; }

mkdir -p build
# Eigener Zwischenordner, damit Tests und App gleichzeitig bauen können.
swift test --scratch-path .build/tests >build/tests.log 2>&1 & TESTS=$!
scripts/build-app.sh test >build/bau.log 2>&1 || { cat build/bau.log; bad "Bau der Testfassung"; exit 1; }
APP=build/ThreeDoTest.app
BIN="$APP/Contents/MacOS/ThreeDoTest"

"$BIN" --selbsttest --auch-verdeckt >build/bedienung.log 2>&1 & P=$!
( sleep 60; kill "$P" 2>/dev/null ) & W=$!
wait "$P"; ENDE=$?
kill "$W" 2>/dev/null; wait "$W" 2>/dev/null
cat build/bedienung.log
# Der Endstand allein reicht nicht: Wird eine hängende Prüfung beendet, meldet macOS trotzdem Erfolg. Sie muss bis zum Schluss gekommen sein.
if [ "$ENDE" = 0 ] && grep -q "^ENDE OHNE FEHLER" build/bedienung.log && ! grep -q "^FEHLER" build/bedienung.log; then ok "Bedienung"; else bad "Bedienung (Ende $ENDE)"; fi

RIGHTS=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert json -o - -)
[ "$RIGHTS" = '{"com.apple.security.app-sandbox":true}' ] && ok "Sandbox an, keine weitere Berechtigung" || bad "Berechtigungen: $RIGHTS"

"$BIN" --demo --ohne-maus --speicher >build/speicher.log 2>&1 & P=$!
trap 'kill "$P" 2>/dev/null' EXIT
for _ in $(seq 1 30); do grep -q bereit build/speicher.log && break; sleep 0.5; done
grep -q bereit build/speicher.log && ok "Liste, Eingabe und Einstellungen dreimal geöffnet und geschlossen" || bad "Speicherprüfung startet nicht"
sleep 5
cpu() { ps -p "$P" -o cputime= | awk -F'[:.,]' '{print ($1*60+$2)*100+$3}'; }
C1=$(cpu); sleep 10; C2=$(cpu)
MB=$(footprint -p "$P" 2>/dev/null | awk '/phys_footprint:/ {print $2; exit}')
[ -n "$MB" ] && [ "${MB%.*}" -le "$BUDGET_MB" ] && ok "Speicher danach in Ruhe: $MB MB (Grenze $BUDGET_MB MB)" || bad "Speicher: ${MB:-unbekannt} MB"
[ $((C2 - C1)) -le 10 ] && ok "Rechenzeit in Ruhe: $((C2 - C1)) Hundertstelsekunden in 10 Sekunden" || bad "Rechenzeit in Ruhe: $((C2 - C1)) Hundertstelsekunden in 10 Sekunden"
[ -z "$(lsof -a -i -p "$P" 2>/dev/null)" ] && ok "keine Netzwerkverbindung" || bad "Netzwerkverbindung offen"
LEAKS=$(leaks "$P" 2>&1 | grep -E '^Process [0-9]+: [0-9]+ leaks')
case "$LEAKS" in *": 0 leaks"*) ok "keine Speicherlecks" ;; *) bad "Speicherlecks: ${LEAKS:-nicht messbar}" ;; esac

wait "$TESTS" && ok "Regel-Tests: $(grep -oE 'with [0-9]+ tests' build/tests.log | tail -1 | sed 's/with //;s/tests/bestanden/')" || { tail -30 build/tests.log; bad "Regel-Tests"; }
[ "$FAIL" = 0 ] && echo "ALLES BESTANDEN" || echo "ES GIBT FEHLER"
exit "$FAIL"
