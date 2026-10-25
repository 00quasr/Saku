"""Kopfzeilen für den Browser: CSP, kein Raten des Dateityps, Referrer nur an Saku selbst; mit Passwort kein Cache."""

from saku import config
from saku.web import create_app, markdown_zu_html


def test_sicherheits_kopfzeilen(client):
    for url in ("/", "/keiko/1/loesung", "/static/js/saku.js"):
        kopf = client.get(url).headers
        assert kopf["X-Content-Type-Options"] == "nosniff" and kopf["Referrer-Policy"] == "same-origin"
        csp = kopf["Content-Security-Policy"]
        assert all(r in csp for r in ("connect-src 'self'", "frame-ancestors 'none'", "object-src 'none'", "base-uri 'self'"))


def test_bild_von_aussen_blockiert(client):
    """Markdown setzt Bilder von außen ins HTML; img-src lässt aber nur eigene und data: laden."""
    assert '<img src="https://boese.example/spur.png"' in markdown_zu_html("![x](https://boese.example/spur.png)")
    regeln = dict(r.strip().split(" ", 1) for r in client.get("/").headers["Content-Security-Policy"].split(";"))
    assert regeln["img-src"].split() == ["'self'", "data:"]


def test_mit_passwort_nichts_im_cache(daten, monkeypatch):
    monkeypatch.setattr(config, "PASSWORT", "ein-langes-richtiges-passwort")
    client = create_app(daten).test_client()
    assert client.get("/").headers["Cache-Control"] == "no-store"  # die Weiterleitung zur Anmeldung
    with client.session_transaction() as sitzung:
        sitzung["angemeldet"] = True
    seite = client.get("/")
    assert seite.headers["Cache-Control"] == "no-store" and '"historyCacheSize": 0' in seite.get_data(as_text=True)
    assert client.get("/keiko/1/loesung", headers={"HX-Request": "true"}).headers["Cache-Control"] == "no-store"
    assert "no-store" not in client.get("/static/js/saku.js").headers.get("Cache-Control", "")


def test_lokal_cache_und_htmx_wie_bisher(client):
    """Lokal meldet sich niemand ab: Zurück bleibt schnell (htmx-Abbilder), kein no-store."""
    antwort = client.get("/")
    assert "Cache-Control" not in antwort.headers
    assert "historyCacheSize" not in antwort.get_data(as_text=True)
