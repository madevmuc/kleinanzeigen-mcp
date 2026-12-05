#!/bin/sh
# Installiert den Server aus diesem Repo auf einem NAS/Server mit Docker.
# Aufruf (aus beliebigem Ordner):
#   NAS_HOST=benutzer@adresse sh deploy/kleinanzeigen-mcp-installieren.sh
# NAS_HOST: Benutzer mit sudo-Recht und Adresse des Zielrechners, z. B. admin@192.0.2.10
# Schickt den aktuellen Stand dieses Ordners (auch uncommittete Änderungen) per ssh und startet deploy/kleinanzeigen-mcp-setup.sh dort mit sudo.
# Fragt einmal das SSH-Passwort (die Verbindung wird wiederverwendet) und danach das sudo-Passwort.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$DIR/.." && pwd)
HOST="${NAS_HOST:?Bitte NAS_HOST=benutzer@adresse setzen}"
SOCK="/tmp/kleinanzeigen-ssh-$$"
SSHO="-o ControlMaster=auto -o ControlPath=$SOCK -o ControlPersist=120"
trap 'ssh -o ControlPath="$SOCK" -O exit "$HOST" >/dev/null 2>&1 || true' EXIT
TARX=""
# macOS-tar: keine Erweiterungsattribute ins Paket (sonst Warnungen beim Entpacken auf dem Zielrechner); GNU-tar kennt die Optionen nicht
for o in --no-xattrs --no-mac-metadata; do
  tar $o -cf /dev/null /dev/null 2>/dev/null && TARX="$TARX $o"
done
COPYFILE_DISABLE=1 tar $TARX --exclude=.git --exclude=__pycache__ --exclude=./deploy -czf - -C "$ROOT" . \
  | ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-src.tgz'
ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-mcp-setup.sh' < "$DIR/kleinanzeigen-mcp-setup.sh"
ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-mcp-rauchtest.sh' < "$DIR/kleinanzeigen-mcp-rauchtest.sh"
ssh -t $SSHO "$HOST" "sudo env NAS_IP=${HOST#*@} sh /tmp/kleinanzeigen-mcp-setup.sh"
