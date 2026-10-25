"""Kopfzeilen für den Browser: CSP, kein Raten des Dateityps, Referrer nur an Saku selbst."""

from saku.web import markdown_zu_html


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
