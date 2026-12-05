# Eigene Erweiterung: Kategorie-Filter und Ergebnistabellen

Dieses Repo ist der Stand von Pull Request 1 (lltodoll: neues Suchseiten-Markup, `libatomic1`, `mcp<2`) plus eine Erweiterung der Suche. Die Erweiterung steckt in `src/kleinanzeigen_mcp/` (`client.py`, `enrich.py`, `webtable.py`, `server.py`, `tools/listings.py`).

## Was sie kann

- **Filter je Kategorie:** `category_id`, `seller_type`, `ad_type`, `shipping`, `buy_now`, `attributes` (z. B. `{"notebooks.ram_s": "16gb"}`), `sort`. Gültige Kategorien liefert das Werkzeug `list_categories`, gültige Filter einer Kategorie `get_category_filters`. Ungültige Filter werden abgelehnt (Kleinanzeigen verwirft sie sonst still).
- **Datum und Alter** je Anzeige. Anzeigen älter als 6 Monate werden ausgeblendet (`max_age_days`, Standard 183, `0` = kein Limit).
- **Einzelabruf der Anzeigen** (`enrich`, Standard an, höchstens `enrich_limit`): Volltext, genaues Datum, Versandkosten und die Merkmale der Kategorie.
- **Aus dem Text gelesen:** Modellgeneration, Prozessor, Grafikkarte mit Grafikspeicher, RAM. `min_ram_gb` und `min_vram_gb` filtern darauf; Anzeigen ohne Angabe bleiben als „offen“ sichtbar, mit `strict=true` fallen sie weg.
- **Ausgabe, Pflichtparameter `format`:**
  - `md`: Markdown-Tabelle direkt in der Antwort (für Agenten).
  - `html`: Link auf eine sortier- und filterbare Tabelle (Excel-artige Spaltenfilter, Preis- und Altersfilter, Spaltenauswahl). Die Spalten ergeben sich aus den Merkmalen der Kategorie; bei Fahrrädern sind es weniger als bei Notebooks.

## Starten

Voraussetzung: Docker. Der Server läuft im SSE-Modus mit API-Schlüssel.

```bash
cp .env.server.example .env
# in .env setzen: MCP_API_KEY (langer Zufallswert), MCP_PORT, PUBLIC_BASE_URL (z. B. http://192.0.2.10:55122)
docker compose -f docker-compose.server.yml --env-file .env up -d --build
```

- `PUBLIC_BASE_URL` ist der Anfang der Tabellen-Links. Ohne ihn liefert `format=html` nur einen Pfad und den Hinweis, die Adresse davorzusetzen.
- Bei Claude Code eintragen: `claude mcp add --scope user --transport sse kleinanzeigen <PUBLIC_BASE_URL>/sse --header "Authorization: Bearer <MCP_API_KEY>"`.

## Auf einem NAS oder Server per Skript

```bash
NAS_HOST=benutzer@adresse sh deploy/kleinanzeigen-mcp-installieren.sh
```

Das Skript schickt den aktuellen Stand dieses Ordners per ssh, legt unter `/volume1/docker/kleinanzeigen-mcp` einen API-Schlüssel (`.env`, nur root lesbar) und eine Compose-Datei an (Port 8765, 1,5 GB Speichergrenze), baut das Image und prüft Health, Schutz ohne Schlüssel (401), Verbindung, eine echte Suche, die Filter und die Tabellen. Es ist wiederholbar, der Schlüssel bleibt erhalten. Der Pfad `/volume1/...` ist auf UGOS-NAS zugeschnitten; bei anderen Systemen `BASE` im Setup-Skript anpassen.

## Zu wissen

- Die HTML-Tabelle unter `GET /t/{token}` ist **ohne API-Schlüssel** abrufbar. Der Token ist zufällig, die Tabelle verfällt nach 7 Tagen, höchstens 50 liegen im Speicher. Nur im lokalen Netz anbieten oder `format=md` verwenden. `format=html` gibt es nur im SSE-Modus.
- `get_listing_details` liefert weiterhin keine Bilder und keinen Verkäufer.
- Ohne Tests im Repo; geprüft wurde mit echten Suchen und MCP über SSE.
