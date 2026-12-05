#!/bin/sh
# Rauchtest des Kleinanzeigen-MCP-Servers: prüft gegen die echte Webseite, ob Suche, Anzeigenseite und Verkäuferblock
# noch gelesen werden können (python -m kleinanzeigen_mcp.selftest im Container).
# Wird von kleinanzeigen-mcp-setup.sh nach $BASE/rauchtest.sh kopiert und per root-Cron mehrmals täglich gestartet.
# Von Hand:  sudo sh /volume1/docker/kleinanzeigen-mcp/rauchtest.sh
#
# Ergebnis: $BASE/rauchtest.status (eine Zeile: OK|FEHLER und Zeitpunkt), $BASE/rauchtest.log (die letzten 400 Zeilen).
# Meldung: steht in $BASE/.env eine Zeile NOTIFY_URL=<Adresse>, schickt das Skript bei jedem Wechsel zwischen OK und
# FEHLER einen kurzen Text per HTTP-POST dorthin (z. B. ntfy oder ein Home-Assistant-Webhook). Ohne NOTIFY_URL geschieht
# das nicht. Der Text enthält nur die fehlgeschlagenen Prüfungen, nie den API-Schlüssel.
# Bei einem Fehler wird nach 90 Sekunden einmal wiederholt (kurzfristige Aussetzer der Webseite).
set -u
# Cron startet mit knappem PATH
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
BASE="${BASE:-/volume1/docker/kleinanzeigen-mcp}"
NAME=kleinanzeigen-mcp
LOG="$BASE/rauchtest.log"
STATUS="$BASE/rauchtest.status"
NOTIFY_URL=$(sed -n 's/^NOTIFY_URL=//p' "$BASE/.env" 2>/dev/null | head -1 | tr -d '\r"')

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
OLD=$(cut -d' ' -f1 "$STATUS" 2>/dev/null || true)
NOW=$(date '+%Y-%m-%d %H:%M')
printf '%s %s\n' "$NEW" "$NOW" > "$STATUS"
{ echo "== $NOW $NEW"; echo "$OUT"; } >> "$LOG"
tail -n 400 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"

echo "$OUT"
echo "Status: $NEW ($NOW)"

if [ -n "$NOTIFY_URL" ] && [ "$NEW" != "$OLD" ]; then
  if [ "$NEW" = FEHLER ]; then
    MSG="Kleinanzeigen-MCP: Rauchtest fehlgeschlagen ($NOW). Die Seite wurde vermutlich umgebaut. $(echo "$OUT" | grep '^FEHLER' | tr '\n' ' ')"
    SEND=1
  elif [ "$OLD" = FEHLER ]; then
    MSG="Kleinanzeigen-MCP: Rauchtest wieder in Ordnung ($NOW)."
    SEND=1
  else
    SEND=0   # erster Lauf mit Ergebnis OK: nichts zu melden
  fi
  if [ "$SEND" = 1 ]; then
    curl -fsS -m 20 -d "$MSG" "$NOTIFY_URL" >/dev/null 2>&1 \
      && echo "Meldung gesendet." || echo "WARNUNG: Meldung an NOTIFY_URL ist fehlgeschlagen."
  fi
fi

[ "$NEW" = OK ]
