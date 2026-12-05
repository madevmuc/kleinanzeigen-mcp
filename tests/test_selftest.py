"""Tests für die Bewertung des Rauchtests (selftest.py). Ohne Netzwerk: nur die Urteilsfunktionen."""
import sys
from pathlib import Path
from types import SimpleNamespace as NS

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))

from kleinanzeigen_mcp.selftest import judge_details, judge_enrichment, judge_search  # noqa: E402


def item(price=10.0, adid="1", title="Rad", url="https://x/1"):
    return NS(adid=adid, title=title, url=url, price=price)


def detail(desc="Ein Fahrrad in gutem Zustand, wenig gefahren.", seller=None, details=None, title="Rad"):
    seller = {"name": "Marvin", "typ": "privat", "aktiv_seit": "22.10.2018"} if seller is None else seller
    return NS(title=title, description=desc, seller=seller, details={"Zustand": "Gut"} if details is None else details)


def by_name(checks):
    return {c.name: c for c in checks}


def test_suche_ok_und_kaputt():
    assert judge_search([item(adid=str(i)) for i in range(8)]).ok
    assert not judge_search([item() for _ in range(3)]).ok                      # zu wenige Treffer
    assert not judge_search([item(title="") for _ in range(8)]).ok              # Titel nicht mehr lesbar
    assert not judge_search([item(price=None) for _ in range(8)]).ok            # Preis nicht mehr lesbar
    assert not judge_search([]).ok


def test_details_alles_gut():
    c = by_name(judge_details([detail(), detail(), detail()]))
    assert all(x.ok for x in c.values())


def test_verkaeuferblock_kaputt_ist_kritisch():
    c = by_name(judge_details([detail(seller={}), detail(seller={"name": "X"}), detail(seller={})]))
    assert not c["Verkäufer (Name, Art, aktiv seit)"].ok and c["Verkäufer (Name, Art, aktiv seit)"].critical
    assert c["Beschreibung"].ok


def test_ein_guter_treffer_genuegt():
    c = by_name(judge_details([detail(seller={}), None, detail()]))
    assert c["Verkäufer (Name, Art, aktiv seit)"].ok and c["Anzeigenseite"].ok


def test_merkmale_nur_warnung():
    c = by_name(judge_details([detail(details={})]))
    m = c["Merkmale"]
    assert not m.ok and not m.critical and m.line().startswith("WARNUNG")


def test_alle_seiten_unlesbar():
    c = by_name(judge_details([None, None, detail(title="[ERROR] Title not found")]))
    assert not c["Anzeigenseite"].ok and not c["Beschreibung"].ok


def test_fehlendes_datum_format():
    c = by_name(judge_details([detail(seller={"name": "M", "typ": "privat", "aktiv_seit": "gestern"})]))
    assert not c["Verkäufer (Name, Art, aktiv seit)"].ok


def test_anreicherung():
    ok = judge_enrichment([NS(enriched=True, attrs={"Zustand": "Gut"}), NS(enriched=False, attrs={})])
    assert all(c.ok for c in ok)
    leer = {c.name: c for c in judge_enrichment([NS(enriched=True, attrs={}), NS(enriched=True, attrs={})])}
    assert leer["Anreicherung: Volltext"].ok and not leer["Anreicherung: Merkmale"].ok
    assert not any(c.ok for c in judge_enrichment([]))
