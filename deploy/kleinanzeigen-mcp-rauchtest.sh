#!/bin/sh
# Rauchtest des Kleinanzeigen-MCP-Servers: prüft gegen die echte Webseite, ob Suche, Anzeigenseite und Verkäuferblock
# noch gelesen werden können (python -m kleinanzeigen_mcp.selftest im Container).
# Wird von kleinanzeigen-mcp-setup.sh nach $BASE/rauchtest.sh kopiert und per root-Cron mehrmals täglich gestartet.
# Von Hand:  sudo sh /volume1/docker/kleinanzeigen-mcp/rauchtest.sh
#
# Ergebnis: $BASE/rauchtest.status (eine Zeile: OK|FEHLER und Zeitpunkt), $BASE/rauchtest.log (die letzten 400 Zeilen),
# $BASE/rauchtest.gemeldet (zuletzt erfolgreich gemeldeter Stand).
# Meldung: steht in $BASE/.env eine Zeile NOTIFY_URL=<Adresse>, schickt das Skript bei jedem Wechsel zwischen OK und
# FEHLER einen HTTP-POST mit JSON {"title": ..., "message": ...} dorthin (gedacht für einen Home-Assistant-Webhook, der
# aufs Handy meldet). Ohne NOTIFY_URL geschieht das nicht. Die Nachricht enthält nur die fehlgeschlagenen Prüfungen,
# nie den API-Schlüssel. Probemeldung: sh rauchtest.sh --test
# Bei einem Fehler wird nach 90 Sekunden einmal wiederholt (kurzfristige Aussetzer der Webseite).
set -u
# Cron startet mit knappem PATH
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
BASE="${BASE:-/volume1/docker/kleinanzeigen-mcp}"
NAME=kleinanzeigen-mcp
LOG="$BASE/rauchtest.log"
STATUS="$BASE/rauchtest.status"
NOTIFY_URL=$(sed -n 's/^NOTIFY_URL=//p' "$BASE/.env" 2>/dev/null | head -1 | tr -d "\r\"'")

json() { printf '%s' "$1" | tr '\000-\037' ' ' | sed 's/\\/\\\\/g; s/"/\\"/g'; }
notify() {  # $1 Titel, $2 Text; Rückgabe 0 = gesendet
  [ -n "$NOTIFY_URL" ] || return 2
  curl -fsS -m 20 -H 'Content-Type: application/json' \
    -d "{\"title\":\"$(json "$1")\",\"message\":\"$(json "$2")\"}" "$NOTIFY_URL" >/dev/null 2>&1
}

if [ "${1:-}" = "--test" ]; then
  notify "Kleinanzeigen-MCP" "Probemeldung vom Rauchtest ($(date '+%Y-%m-%d %H:%M')). Wenn das auf dem Handy ankommt, funktioniert die Meldung." \
    && { echo "Probemeldung gesendet (der Empfänger hat sie angenommen; ob sie auf dem Handy ankommt, bitte dort prüfen)."; exit 0; }
  [ -n "$NOTIFY_URL" ] && echo "FEHLER: Senden an NOTIFY_URL fehlgeschlagen." || echo "FEHLER: In $BASE/.env steht keine NOTIFY_URL."
  exit 1
fi

run() {
  if ! docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null | grep -q true; then
    echo "FEHLER  Container $NAME läuft nicht"
    echo "RAUCHTEST: FEHLGESCHLAGEN"
    return 1
  fi
  docker exec "$NAME" python -m kleinanzeigen_mcp.selftest 2>&1
}

OUT=$(run)
if ! echo "$OUT" | grep -q '^RAUCHTEST: OK'; then
  sleep 90
  OUT=$(run)
fi

if echo "$OUT" | grep -q '^RAUCHTEST: OK'; then NEW=OK; else NEW=FEHLER; fi
NOW=$(date '+%Y-%m-%d %H:%M')
printf '%s %s\n' "$NEW" "$NOW" > "$STATUS"
{ echo "== $NOW $NEW"; echo "$OUT"; } >> "$LOG"
tail -n 400 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"

echo "$OUT"
echo "Status: $NEW ($NOW)"

# Gemeldet wird nach dem zuletzt erfolgreich GEMELDETEN Stand (nicht nach dem Status): kam eine Meldung nicht an,
# wird sie beim nächsten Lauf wiederholt.
if [ -n "$NOTIFY_URL" ]; then
  REPORTED=$(cat "$BASE/rauchtest.gemeldet" 2>/dev/null || true)
  if [ "$NEW" = FEHLER ] && [ "$REPORTED" != FEHLER ]; then
    notify "Kleinanzeigen-MCP gestört" "Rauchtest fehlgeschlagen ($NOW). Die Seite wurde vermutlich umgebaut. $(echo "$OUT" | grep '^FEHLER' | head -n 6 | tr '\n' ' ')" \
      && { echo FEHLER > "$BASE/rauchtest.gemeldet"; echo "Meldung gesendet."; } || echo "WARNUNG: Meldung an NOTIFY_URL ist fehlgeschlagen (nächster Lauf versucht es erneut)."
  elif [ "$NEW" = OK ] && [ "$REPORTED" = FEHLER ]; then
    notify "Kleinanzeigen-MCP in Ordnung" "Rauchtest wieder in Ordnung ($NOW)." \
      && { echo OK > "$BASE/rauchtest.gemeldet"; echo "Meldung gesendet."; } || echo "WARNUNG: Meldung an NOTIFY_URL ist fehlgeschlagen (nächster Lauf versucht es erneut)."
  elif [ "$NEW" = OK ] && [ -z "$REPORTED" ]; then
    echo OK > "$BASE/rauchtest.gemeldet"   # erster Lauf mit Ergebnis OK: nichts zu melden
  fi
fi

[ "$NEW" = OK ]
