# Eigene Erweiterung: Kategorie-Filter und Ergebnistabellen

Dieses Repo ist der Stand von Pull Request 1 (lltodoll: neues Suchseiten-Markup, `libatomic1`, `mcp<2`) plus eine Erweiterung der Suche. Wer wen ergänzt hat, steht im README unter „Herkunft und Dank“. Die Erweiterung steckt in `src/kleinanzeigen_mcp/` (`client.py`, `enrich.py`, `webtable.py`, `server.py`, `tools/listings.py`).

## Was sie kann

- **Filter je Kategorie:** `category_id`, `seller_type`, `ad_type`, `shipping`, `buy_now`, `attributes` (z. B. `{"notebooks.ram_s": "16gb"}`), `sort`. Gültige Kategorien liefert das Werkzeug `list_categories`, gültige Filter einer Kategorie `get_category_filters`. Ungültige Filter werden abgelehnt (Kleinanzeigen verwirft sie sonst still).
- **Datum und Alter** je Anzeige. Anzeigen älter als 6 Monate werden ausgeblendet (`max_age_days`, Standard 183, `0` = kein Limit).
- **Einzelabruf der Anzeigen** (`enrich`, Standard an, höchstens `enrich_limit`): Volltext, genaues Datum, Versandkosten und die Merkmale der Kategorie.
- **Aus dem Text gelesen:** Modellgeneration, Prozessor, Grafikkarte mit Grafikspeicher, RAM. `min_ram_gb` und `min_vram_gb` filtern darauf; Anzeigen ohne Angabe bleiben als „offen“ sichtbar, mit `strict=true` fallen sie weg. Ein **`*`** hinter einem Wert heißt: aus dem Anzeigentext gelesen, kann falsch sein; ohne `*` hat der Verkäufer den Wert als Merkmal der Anzeige eingetragen. Die Erkennung ist bewusst vorsichtig: Höchstwerte („max. 64 GB“, „aufrüstbar bis“), Aufzählungen („64 / 96 / 128 GB“) und nackte Zahlen im Titel zählen nicht als RAM, eine Zahl wie „5600“ (DDR5-5600) ist keine Grafikkarte. Gerätespezifische Muster (Apple-Modelle, Radeon Pro 5xxx) greifen nur bei erkannten Apple-Geräten.
- **Detailansicht** (`get_listing_details`): Beschreibung, Merkmale (Zustand, Art ...) und **Verkäufer**: Name, privat oder gewerblich, „aktiv seit“, Abzeichen (z. B. „TOP Zufriedenheit“), Zahl seiner Anzeigen und Link zum Profil. Fehlende Angaben fehlen in der Ausgabe, sie werden nie erfunden. Bilder liefert das Werkzeug nicht.
- **Gesuche:** Anzeigen, die als Angebot eingestellt sind, aber ein Gesuch oder einen Ankauf meinen (Titel beginnt mit „Suche“, enthält „Ankauf“ oder „Gesuch“), werden ausgeblendet (`hide_wanted`, Standard an).
- **Ausgabe, Parameter `format` (Standard `md`):**
  - `md`: Markdown-Tabelle direkt in der Antwort (für Agenten). Im Servermodus weist die Antwort den Agenten darauf hin, dass es dieselbe Suche auch als HTML-Tabelle gibt.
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
- Bei mehreren Suchwörtern verlangt Kleinanzeigen alle gleichzeitig (kein ODER). Bei 0 Treffern weist die Antwort darauf hin.
- **Rauchtest:** Kleinanzeigen baut die Seite gelegentlich um; die Auswerter liefern dann leere Spalten statt Fehlern. `python -m kleinanzeigen_mcp.selftest` prüft gegen die echte Webseite Suche, Volltext und Merkmale der Anreicherung, Anzeigenseite, Beschreibung und Verkäuferblock (Ausgang 0 oder 1, dauert etwa 10 Sekunden). Das Setup-Skript installiert `rauchtest.sh` neben der Compose-Datei und startet es 4-mal täglich per root-Cron (03:23, 09:23, 15:23, 21:23). Ergebnis: `rauchtest.status` (OK oder FEHLER mit Zeitpunkt), `rauchtest.log` und `rauchtest.gemeldet` (zuletzt erfolgreich gemeldeter Stand: eine nicht angekommene Meldung wird beim nächsten Lauf wiederholt). Bei einem Fehler wird nach 90 Sekunden einmal wiederholt. Steht in der `.env` eine Zeile `NOTIFY_URL=<Adresse>`, geht bei jedem Wechsel zwischen OK und FEHLER ein HTTP-POST mit JSON `{"title": …, "message": …}` dorthin (gedacht für einen Home-Assistant-Webhook, der aufs Handy meldet); ohne diese Zeile wird nichts gesendet. Einrichten und prüfen: `NAS_HOST=benutzer@adresse NOTIFY_URL=<Adresse> sh deploy/kleinanzeigen-mcp-melden.sh` (setzt die Zeile und schickt eine Probemeldung; später jederzeit `sudo sh /volume1/docker/kleinanzeigen-mcp/rauchtest.sh --test`). Von Hand: `sudo sh /volume1/docker/kleinanzeigen-mcp/rauchtest.sh`. Der Test startet einen zweiten Chromium im Container (Speichergrenze 1,5 GB, Bilder und Schriften werden nicht geladen).
- Tests: `tests/test_enrich.py` prüft die Textauswertung an echten Anzeigentexten aus mehreren Kategorien, `tests/test_seller.py` den Verkäuferblock an Blöcken echter Seiten, `tests/test_selftest.py` die Bewertung des Rauchtests (alles ohne Netzwerk, `pytest tests/test_enrich.py tests/test_seller.py tests/test_selftest.py`). Darüber hinaus wurde mit echten Suchen und MCP über SSE geprüft.
