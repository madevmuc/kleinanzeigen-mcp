"""Rauchtest gegen die echte Webseite: sind Suche, Anzeigenseite, Merkmale und Verkäuferblock noch lesbar?

Aufruf (im Container):  python -m kleinanzeigen_mcp.selftest
Ausgabe: je Prüfung eine Zeile, zuletzt "RAUCHTEST: OK" oder "RAUCHTEST: FEHLGESCHLAGEN"; Exit-Code 0 oder 1.
Zweck: Kleinanzeigen baut die Seite gelegentlich um. Dann liefern die Auswerter stillschweigend leere Spalten
statt Fehlern; dieser Test merkt das, bevor es jemand in einer Tabelle sieht.
"""
import asyncio
import logging
import re
import sys
import time
from dataclasses import dataclass
from typing import Any, List, Optional, Sequence

QUERY = "fahrrad"
LOCATION = "München"
CANDIDATES = 3          # so viele Anzeigenseiten werden geprüft; für jede Prüfung genügt ein Treffer
TOTAL_TIMEOUT = 150.0   # Sekunden für den ganzen Test


@dataclass
class Check:
    name: str
    ok: bool
    detail: str = ""
    critical: bool = True   # nicht kritisch = nur Warnung, ändert den Ausgang nicht

    def line(self) -> str:
        mark = "OK" if self.ok else ("FEHLER" if self.critical else "WARNUNG")
        return f"{mark:8}{self.name}" + (f": {self.detail}" if self.detail else "")


def judge_search(items: Sequence[Any]) -> Check:
    """Suche liefert genug Treffer mit Kennung, Titel, Adresse und mehrheitlich Preis."""
    n = len(items)
    complete = [i for i in items if getattr(i, "adid", "") and getattr(i, "title", "") and getattr(i, "url", "")]
    priced = [i for i in complete if getattr(i, "price", None) is not None]
    ok = n >= 5 and len(complete) == n and len(priced) * 2 >= n
    return Check("Suche", ok, f"{n} Treffer, {len(priced)} mit Preis")


def judge_enrichment(items: Sequence[Any]) -> List[Check]:
    """Anreicherung der Suchtreffer (gleiche Auswerter wie in den Tabellen): Volltext und Merkmale."""
    full = [i for i in items if getattr(i, "enriched", False)]
    attrs = [i for i in full if getattr(i, "attrs", None)]
    return [
        Check("Anreicherung: Volltext", bool(full), f"{len(full)} Treffer mit Volltext"),
        Check("Anreicherung: Merkmale", bool(attrs), f"{len(attrs)} von {len(full)} mit Merkmalen"),
    ]


def judge_details(details: Sequence[Optional[Any]]) -> List[Check]:
    """Anzeigenseiten: Seite lesbar, Beschreibung, Verkäuferblock, Merkmale (nur Warnung)."""
    got = [d for d in details if d is not None and not str(getattr(d, "title", "")).startswith("[ERROR]")]
    checks = [Check("Anzeigenseite", bool(got), f"{len(got)} von {len(details)} lesbar")]
    desc = [d for d in got if len(getattr(d, "description", "") or "") >= 20]
    checks.append(Check("Beschreibung", bool(desc), f"{len(desc)} von {len(got)}"))
    seller = [
        d for d in got
        if (getattr(d, "seller", None) or {}).get("name")
        and (d.seller or {}).get("typ") in ("privat", "gewerblich")
        and re.fullmatch(r"\d{2}\.\d{2}\.\d{4}", (d.seller or {}).get("aktiv_seit", ""))
    ]
    checks.append(Check("Verkäufer (Name, Art, aktiv seit)", bool(seller), f"{len(seller)} von {len(got)}"))
    attrs = [d for d in got if getattr(d, "details", None)]
    checks.append(Check("Merkmale", bool(attrs), f"{len(attrs)} von {len(got)}", critical=False))
    return checks


async def _run() -> List[Check]:
    from .client import KleinanzeigenClient

    async with KleinanzeigenClient() as client:
        try:
            result = await client.search_listings(query=QUERY, location=LOCATION, page_count=1, enrich_limit=5)
        except Exception as e:
            return [Check("Suche", False, f"{type(e).__name__}: {e}")]
        checks = [judge_search(result.items)] + judge_enrichment(result.items)
        candidates = [i for i in result.items if i.price is not None][:CANDIDATES]
        details = []
        for item in candidates:
            try:
                details.append(await client.get_listing_details(item.adid))
            except Exception as e:
                logging.getLogger(__name__).warning("Anzeige %s nicht lesbar: %s", item.adid, e)
                details.append(None)
        if not details:
            checks.append(Check("Anzeigenseite", False, "keine Anzeige mit Preis zum Prüfen"))
        else:
            checks.extend(judge_details(details))
        return checks


def main() -> int:
    logging.basicConfig(level=logging.WARNING)
    t0 = time.monotonic()
    try:
        checks = asyncio.run(asyncio.wait_for(_run(), TOTAL_TIMEOUT))
    except asyncio.TimeoutError:
        checks = [Check("Gesamtlauf", False, f"länger als {TOTAL_TIMEOUT:.0f} s")]
    except Exception as e:  # Browser startet nicht o. Ä.
        checks = [Check("Start", False, f"{type(e).__name__}: {e}")]
    for c in checks:
        print(c.line())
    ok = all(c.ok for c in checks if c.critical)
    print(f"Dauer: {time.monotonic() - t0:.0f} s")
    print("RAUCHTEST: " + ("OK" if ok else "FEHLGESCHLAGEN"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
