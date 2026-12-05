#!/bin/sh
# Installiert den Kleinanzeigen-MCP-Server (Sprayer115/ebay-kleinanzeigen-api-mcp) als Docker-Dienst auf dem NAS.
# Läuft als root auf dem NAS: sudo sh /tmp/kleinanzeigen-mcp-setup.sh
#
# Was es tut:
#  1. lädt den Quellcode in der geprüften Fassung (festes Commit aus Pull Request 1 des Projekts) nach /volume1/docker/kleinanzeigen-mcp/src
#  2. legt beim ersten Lauf einen API-Schlüssel an (/volume1/docker/kleinanzeigen-mcp/.env, nur root lesbar)
#  3. schreibt eine eigene Compose-Datei (Port 8765, 1,5 GB Speichergrenze, Neustart automatisch)
#  4. baut das Image (dauert beim ersten Mal einige Minuten, lädt Chromium) und startet den Dienst
#  5. prüft: Health, Schutz ohne Schlüssel (401), Verbindung mit Schlüssel, echte Suche auf kleinanzeigen.de
# Wiederholbar. Druckt den Schlüssel nie.
set -eu

# Basis: Pull Request 1 (lltodoll, offen, nicht gemergt): neues Suchseiten-Markup + libatomic1 + mcp<2; Diff gegen 32d1f7d am 5.12. gelesen
# Darauf eigene Erweiterung (Overlay, kommt vom Mac-Skript als /tmp/kleinanzeigen-overlay.tgz): Kategorie- und Zusatzfilter,
# Tools list_categories und get_category_filters.
REPO=lltodoll/ebay-kleinanzeigen-api-mcp
COMMIT=5887726318ab37961b6ff5b4cf7c76d507ad6361
BASE=/volume1/docker/kleinanzeigen-mcp
PORT=8765
NAS_IP="${NAS_IP:?FEHLER: NAS_IP fehlt (bitte über kleinanzeigen-mcp-installieren.sh starten)}"
NAME=kleinanzeigen-mcp

[ "$(id -u)" -eq 0 ] || { echo "FEHLER: bitte mit sudo ausführen"; exit 1; }
command -v docker >/dev/null || { echo "FEHLER: docker fehlt"; exit 1; }

echo "== 1/5 Quellcode ($COMMIT)"
mkdir -p "$BASE"
rm -rf "$BASE/src.neu" && mkdir -p "$BASE/src.neu"
curl -fsSL "https://codeload.github.com/$REPO/tar.gz/$COMMIT" | tar xz -C "$BASE/src.neu" --strip-components=1
[ -f "$BASE/src.neu/Dockerfile.mcp" ] || { echo "FEHLER: Download unvollständig"; exit 1; }
rm -rf "$BASE/src" && mv "$BASE/src.neu" "$BASE/src"

# Prüfung, dass die Korrekturen im geladenen Stand stecken (mcp<2, libatomic1 in beiden Stufen, neues Such-Markup)
grep -q 'mcp>=1.1.2,<2' "$BASE/src/pyproject.toml" || { echo "FEHLER: mcp-Pin fehlt"; exit 1; }
[ "$(grep -c libatomic1 "$BASE/src/Dockerfile.mcp")" = 2 ] || { echo "FEHLER: libatomic1 nicht in beiden Stufen"; exit 1; }
grep -q 'article\[data-adid\]' "$BASE/src/src/kleinanzeigen_mcp/client.py" || { echo "FEHLER: neues Such-Markup fehlt"; exit 1; }

# Eigene Erweiterung darüberlegen (Filter je Kategorie)
[ -f /tmp/kleinanzeigen-overlay.tgz ] || { echo "FEHLER: /tmp/kleinanzeigen-overlay.tgz fehlt (bitte über kleinanzeigen-mcp-installieren.sh starten)"; exit 1; }
tar xzf /tmp/kleinanzeigen-overlay.tgz -C "$BASE/src"
grep -q 'FILTER_OVERLAY v2' "$BASE/src/src/kleinanzeigen_mcp/client.py" || { echo "FEHLER: Overlay nicht angewendet"; exit 1; }
grep -q 'FILTER_OVERLAY v2' "$BASE/src/src/kleinanzeigen_mcp/tools/listings.py" || { echo "FEHLER: Overlay (Tools) nicht angewendet"; exit 1; }
[ -f "$BASE/src/src/kleinanzeigen_mcp/enrich.py" ] && [ -f "$BASE/src/src/kleinanzeigen_mcp/webtable.py" ] || { echo "FEHLER: Overlay (enrich/webtable) nicht angewendet"; exit 1; }
echo "Overlay (Filter je Kategorie, Datum/Alter, Tabellen) angewendet."

echo "== 2/5 API-Schlüssel"
if [ ! -f "$BASE/.env" ]; then
  KEY=$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')
  ( umask 077; printf 'MCP_API_KEY=%s\nMCP_PORT=%s\nLOG_LEVEL=INFO\n' "$KEY" "$PORT" > "$BASE/.env" )
  echo "Neuer Schlüssel angelegt (in $BASE/.env)."
else
  echo "Schlüssel vorhanden, bleibt unverändert."
fi
chmod 600 "$BASE/.env"

echo "== 3/5 Port und Compose-Datei"
if docker ps --format '{{.Names}}' | grep -qx "$NAME"; then
  echo "Container läuft schon, wird neu gebaut."
elif (ss -ltn 2>/dev/null || netstat -ltn 2>/dev/null) | grep -q ":$PORT "; then
  echo "FEHLER: Port $PORT ist belegt. Anderen Port in $BASE/.env (MCP_PORT) und im Skript (PORT) wählen."; exit 1
fi
cat > "$BASE/docker-compose.yml" <<YML
services:
  kleinanzeigen-mcp:
    image: kleinanzeigen-mcp:latest
    build:
      context: ./src
      dockerfile: Dockerfile.mcp
    container_name: $NAME
    restart: unless-stopped
    environment:
      TRANSPORT_MODE: sse
      HOST: 0.0.0.0
      PORT: "8000"
      LOG_LEVEL: \${LOG_LEVEL:-INFO}
      MCP_API_KEY: \${MCP_API_KEY}
      PUBLIC_BASE_URL: http://$NAS_IP:\${MCP_PORT:-$PORT}
    ports:
      - "\${MCP_PORT:-$PORT}:8000"
    mem_limit: 1536m
    cpus: 2.0
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/', timeout=5).read()"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 40s
YML
cd "$BASE"
docker compose config -q && echo "Compose-Datei ist gültig."

echo "== 4/5 Bauen und starten (erster Lauf: mehrere Minuten)"
docker compose build >"$BASE/build.log" 2>&1 &
BP=$!
LAST=""
while kill -0 "$BP" 2>/dev/null; do
  CUR=$(grep -E '^Step ' "$BASE/build.log" | tail -1 | cut -c1-90)
  [ "$CUR" = "$LAST" ] || { echo "   $CUR"; LAST="$CUR"; }
  sleep 10
done
wait "$BP" || { echo "FEHLER: Bau fehlgeschlagen. Letzte Zeilen aus $BASE/build.log:"; tail -25 "$BASE/build.log"; exit 1; }
echo "Bau fertig."
docker compose up -d

echo "== 5/5 Prüfung"
i=0
until [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/" || true)" = "200" ]; do
  i=$((i+1))
  if [ $i -ge 24 ]; then echo "FEHLER: Dienst antwortet nicht. Log:"; docker compose logs --tail 30; exit 1; fi
  sleep 5
done
echo "Health: OK"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/sse" || true)
echo "Ohne Schlüssel /sse: HTTP $CODE (erwartet 401)"
FAIL=0
[ "$CODE" = "401" ] || { echo "FEHLER: /sse ohne Schlüssel müsste 401 liefern"; FAIL=1; }
KEY=$(sed -n 's/^MCP_API_KEY=//p' "$BASE/.env")
if curl -s -m 3 -H "Authorization: Bearer $KEY" "http://127.0.0.1:$PORT/sse" | grep -q "endpoint"; then
  echo "Mit Schlüssel /sse: Verbindung OK"
else
  echo "FEHLER: Mit Schlüssel kam kein SSE-Endpunkt zurück"; FAIL=1
fi
echo "Echte Suche (Fahrrad, München, 1 Seite) ..."
OUT=$(docker exec "$NAME" python -c "
import asyncio, sys
from kleinanzeigen_mcp.client import KleinanzeigenClient
async def main():
    async with KleinanzeigenClient() as c:
        r = await c.search_listings(query='fahrrad', location='München', page_count=1, enrich=False)
        print('Treffer:', len(r.items))
        for x in r.items[:3]: print(' -', x.title, x.price, x.listing_date)
        print('SUCHE-TEST:', 'OK' if r.items else 'FEHLGESCHLAGEN')
asyncio.run(main())
" 2>&1 | grep -v ' - INFO - ' | tail -8)
echo "$OUT"
echo "$OUT" | grep -q 'SUCHE-TEST: OK' || FAIL=1

echo "Filter-Test (Kategorie 278 = Notebooks, 16 GB RAM, privat, bis 900 EUR) ..."
OUT=$(docker exec "$NAME" python -c "
import asyncio, sys
from kleinanzeigen_mcp.client import KleinanzeigenClient
async def main():
    ok = True
    async with KleinanzeigenClient() as c:
        cats = await c.list_categories()
        print('Kategorien:', len(cats))
        f = await c.get_category_filters(278)
        keys = [g['key'] for g in f['filters']]
        print('Filter Notebooks (ohne Suchwort):', len(keys), keys[:5])
        ok = ok and len(keys) >= 8
        r = await c.search_listings(category_id=278, attributes={'notebooks.ram_s': '16gb'}, seller_type='privat', max_price=900, enrich=False)
        print('Treffer gefiltert (ohne Suchwort):', len(r.items))
        ok = ok and len(r.items) > 0
        r = await c.search_listings(query='macbook', category_id=278, attributes={'notebooks.ram_s': '16gb', 'notebooks.processor_s': ['apple_m1', 'apple_m2']}, shipping='ja', sort='preis_aufsteigend', enrich=False)
        print('Treffer MacBook M1/M2, 16 GB, Versand:', len(r.items))
        ok = ok and len(r.items) > 0
        try:
            await c.search_listings(query='macbook', category_id=278, attributes={'notebooks.ram_s': '99gb'}, enrich=False)
            print('FEHLER: ungueltiger Filter wurde nicht abgelehnt'); ok = False
        except Exception:
            print('Ungueltiger Filter abgelehnt: OK')
    print('FILTER-TEST:', 'OK' if ok else 'FEHLGESCHLAGEN')
asyncio.run(main())
" 2>&1 | grep -v ' - INFO - ' | tail -10)
echo "$OUT"
echo "$OUT" | grep -q 'FILTER-TEST: OK' || FAIL=1

echo "Tabellen-Test (iMac, Versand, 6 Monate, md und html) ..."
OUT=$(docker exec "$NAME" python -c "
import asyncio, re
from kleinanzeigen_mcp.client import KleinanzeigenClient
from kleinanzeigen_mcp.tools.listings import _search_listings_impl
from kleinanzeigen_mcp.webtable import get_table
async def main():
    ok = True
    async with KleinanzeigenClient() as c:
        r = await c.search_listings(query='imac', category_id=228, shipping='ja', page_count=2, enrich_limit=8)
        dated = sum(1 for i in r.items if i.listing_date)
        print('iMac-Treffer:', len(r.items), '| zu alt ausgeblendet:', r.hidden_old, '| mit Volltext:', r.enriched, '| mit Datum:', dated)
        ok = ok and len(r.items) > 0 and r.enriched > 0 and dated >= len(r.items) // 2
        ok = ok and all(i.age_days <= 183 for i in r.items if i.age_days is not None)
    out = await _search_listings_impl(query='imac', category_id=228, shipping='ja', page_count=1, enrich_limit=3, format='html')
    m = re.search(r'/t/([A-Za-z0-9_-]+)', out)
    html = get_table(m.group(1)) if m else None
    print('HTML-Tabelle erzeugt:', bool(html and 'Preis von' in html))
    ok = ok and bool(html and 'Preis von' in html)
    md = await _search_listings_impl(query='imac', category_id=228, shipping='ja', page_count=1, enrich_limit=3, format='md')
    mdok = '| Alter |' in md and '|---|' in md
    print('Markdown-Tabelle erzeugt:', mdok)
    ok = ok and mdok
    no = await _search_listings_impl(query='imac')
    ok = ok and 'format fehlt' in no
    print('TABELLEN-TEST:', 'OK' if ok else 'FEHLGESCHLAGEN')
asyncio.run(main())
" 2>&1 | grep -v ' - INFO - ' | tail -10)
echo "$OUT"
echo "$OUT" | grep -q 'TABELLEN-TEST: OK' || FAIL=1
# Die HTML-Seite selbst über den laufenden Server prüfen (anderer Prozess als das Testskript: nur der 404-Fall)
CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/t/gibt-es-nicht" || true)
echo "Unbekannte Tabelle /t/...: HTTP $CODE (erwartet 404)"
[ "$CODE" = "404" ] || FAIL=1
if [ "$FAIL" != "0" ]; then echo "FEHLER: Mindestens ein Test ist fehlgeschlagen (siehe oben)."; exit 1; fi
echo "== Speicher"
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' "$NAME"
free -m | sed -n 1,2p
echo "Fertig. Adresse im LAN: http://$NAS_IP:$PORT/sse  (Authorization: Bearer <Schlüssel aus $BASE/.env>)"
