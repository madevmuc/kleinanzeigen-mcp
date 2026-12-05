#!/bin/sh
# Läuft auf dem Mac: überträgt kleinanzeigen-mcp-setup.sh und die eigene Erweiterung (Ordner kleinanzeigen-overlay)
# per Standardeingabe aufs NAS (kein Längenlimit für Befehlszeilen) und führt das Skript dort mit sudo aus.
# Fragt einmal das SSH-Passwort (die Verbindung wird wiederverwendet) und danach das sudo-Passwort.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
# Ziel: NAS_HOST=benutzer@adresse (z. B. admin@192.0.2.10), Benutzer mit sudo-Recht
HOST="${NAS_HOST:?Bitte NAS_HOST=benutzer@adresse setzen}"
SOCK="/tmp/kleinanzeigen-ssh-$$"
SSHO="-o ControlMaster=auto -o ControlPath=$SOCK -o ControlPersist=120"
trap 'ssh -o ControlPath="$SOCK" -O exit "$HOST" >/dev/null 2>&1 || true' EXIT
COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata --exclude=__pycache__ -czf - -C "$DIR/kleinanzeigen-overlay" . \
  | ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-overlay.tgz'
ssh $SSHO "$HOST" 'cat > /tmp/kleinanzeigen-mcp-setup.sh' < "$DIR/kleinanzeigen-mcp-setup.sh"
ssh -t $SSHO "$HOST" "sudo env NAS_IP=${HOST#*@} sh /tmp/kleinanzeigen-mcp-setup.sh"
