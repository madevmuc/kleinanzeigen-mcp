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
trap 'ssh -o ControlPath="$SOCK" -O exit "$HOST" >/dev/null 2>&1 || true' EXIT
ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-mcp-rauchtest.sh' < "$DIR/kleinanzeigen-mcp-rauchtest.sh"
ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-mcp-melden-setup.sh' <<'REMOTE'
set -eu
BASE=/volume1/docker/kleinanzeigen-mcp
[ -f "$BASE/.env" ] || { echo "FEHLER: $BASE/.env fehlt (zuerst kleinanzeigen-mcp-installieren.sh ausführen)"; exit 1; }
install -m 755 /tmp/kleinanzeigen-mcp-rauchtest.sh "$BASE/rauchtest.sh"
sed -i '/^NOTIFY_URL=/d' "$BASE/.env"
printf 'NOTIFY_URL=%s\n' "$NOTIFY_URL" >> "$BASE/.env"
chmod 600 "$BASE/.env"
sh "$BASE/rauchtest.sh" --test
REMOTE
ssh -t $SSHO "$HOST" "sudo env NOTIFY_URL='$NOTIFY_URL' sh /tmp/kleinanzeigen-mcp-melden-setup.sh"
