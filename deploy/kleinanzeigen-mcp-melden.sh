#!/bin/sh
# Richtet die Meldung des Rauchtests auf dem Zielrechner ein (und aktualisiert dabei rauchtest.sh).
# Aufruf (aus beliebigem Ordner):
#   NAS_HOST=benutzer@adresse NOTIFY_URL=http://adresse:8123/api/webhook/<kennung> sh deploy/kleinanzeigen-mcp-melden.sh
# NOTIFY_URL: Empfänger, der einen HTTP-POST mit JSON {"title": ..., "message": ...} annimmt, z. B. ein Home-Assistant-Webhook.
# Was es ändert: kopiert rauchtest.sh nach /volume1/docker/kleinanzeigen-mcp, setzt dort in der .env die Zeile NOTIFY_URL
# (eine vorhandene wird ersetzt, die Datei bleibt nur für root lesbar) und schickt eine Probemeldung.
# Erfolg: "Probemeldung gesendet." und die Meldung erscheint auf dem Empfänger. Wiederholbar. Die Adresse wird nicht ausgegeben.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
HOST="${NAS_HOST:?Bitte NAS_HOST=benutzer@adresse setzen}"
: "${NOTIFY_URL:?Bitte NOTIFY_URL=<Adresse des Empfängers> setzen}"
SOCK="/tmp/kleinanzeigen-ssh-$$"
SSHO="-o ControlMaster=auto -o ControlPath=$SOCK -o ControlPersist=120"
RD=""
cleanup() {
  [ -z "$RD" ] || ssh -o ControlPath="$SOCK" "$HOST" "rm -rf '$RD'" >/dev/null 2>&1 || true
  ssh -o ControlPath="$SOCK" -O exit "$HOST" >/dev/null 2>&1 || true
}
trap cleanup EXIT
# privates Arbeitsverzeichnis auf dem Zielrechner; die Adresse reist über die Standardeingabe, nie in einer Befehlszeile
RD=$(ssh $SSHO "$HOST" 'umask 077; mktemp -d')
ssh $SSHO "$HOST" "umask 077; cat > '$RD/rauchtest.sh'" < "$DIR/kleinanzeigen-mcp-rauchtest.sh"
printf '%s\n' "$NOTIFY_URL" | ssh $SSHO "$HOST" "umask 077; cat > '$RD/notify_url'"
ssh $SSHO "$HOST" "umask 077; cat > '$RD/setup.sh'" <<'REMOTE'
set -eu
D=$(dirname "$0")
BASE=/volume1/docker/kleinanzeigen-mcp
[ -f "$BASE/.env" ] || { echo "FEHLER: $BASE/.env fehlt (zuerst kleinanzeigen-mcp-installieren.sh ausführen)"; exit 1; }
NOTIFY_URL=$(head -1 "$D/notify_url")
[ -n "$NOTIFY_URL" ] || { echo "FEHLER: NOTIFY_URL ist leer"; exit 1; }
install -m 755 "$D/rauchtest.sh" "$BASE/rauchtest.sh"
sed -i '/^NOTIFY_URL=/d' "$BASE/.env"
printf 'NOTIFY_URL=%s\n' "$NOTIFY_URL" >> "$BASE/.env"
chmod 600 "$BASE/.env"
rm -f "$BASE/rauchtest.gemeldet"   # ein neuer Empfänger soll einen bestehenden Fehler noch einmal gemeldet bekommen
sh "$BASE/rauchtest.sh" --test
REMOTE
ssh -t $SSHO "$HOST" "sudo sh '$RD/setup.sh'"
