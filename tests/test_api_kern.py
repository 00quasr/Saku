"""Schnittstelle für die iOS-App (docs/API.md): Server-Auskunft, Anmeldung als JSON, Fehler als JSON, Inhalts-Dokumente."""

import pytest
from markupsafe import Markup

from saku import config
from saku.web import create_app
from saku.web.routen import anmeldung, api
from tests.api_hilfe import beispiel, gleiche_gestalt

PASSWORT = "ein-langes-richtiges-passwort"


@pytest.fixture(autouse=True)
def frisch(monkeypatch):
    anmeldung._fehlversuche.clear()
    monkeypatch.setattr(anmeldung, "VERZOEGERUNG", 0)


@pytest.fixture
def gesichert(daten, monkeypatch):
    """Client einer App mit Passwort, wie im Netz."""
    monkeypatch.setattr(config, "PASSWORT", PASSWORT)
    app = create_app(daten)
    app.config["TESTING"] = True
    return app.test_client()


def test_server_auskunft_ohne_passwort(client):
    daten = beispiel(client.get("/api/server"), "server")
    assert daten["name"] == "Saku" and daten["passwort"] is False and daten["angemeldet"] is True
    assert daten["farbschema"] in ("hell", "dunkel", "system")
    assert client.post("/api/anmelden", json={}).get_json() == {"angemeldet": True}  # ohne Passwort gibt es nichts zu prüfen


def test_mit_passwort_nur_nach_der_anmeldung(gesichert):
    auskunft = gesichert.get("/api/server").get_json()  # frei, verrät aber nichts außer „Passwort nötig“
    assert auskunft == {"name": "Saku", "api": 1, "passwort": True, "angemeldet": False}
    antwort = gesichert.get("/api/irgendwas")
    assert antwort.status_code == 401 and antwort.get_json() == {"fehler": "Nicht angemeldet."}  # JSON statt Weiterleitung
    falsch = gesichert.post("/api/anmelden", json={"passwort": "geraten"})
    assert falsch.status_code == 401 and falsch.get_json() == {"fehler": "Das Passwort stimmt nicht."}
    assert gesichert.post("/api/anmelden", json={"passwort": PASSWORT}).get_json() == {"angemeldet": True}
    assert gesichert.get("/api/server").get_json()["angemeldet"] is True
    assert gesichert.get("/").status_code == 200  # dieselbe Sitzung wie die Web-Oberfläche
    assert gesichert.post("/api/abmelden").get_json() == {"angemeldet": False}
    assert gesichert.get("/api/irgendwas").status_code == 401


def test_sperre_gilt_fuer_app_und_anmeldeseite_gemeinsam(gesichert):
    for _ in range(anmeldung.VERSUCHE - 1):
        assert gesichert.post("/api/anmelden", json={"passwort": "geraten"}).status_code == 401
    assert gesichert.post("/anmelden", data={"passwort": "geraten"}).status_code == 401
    gesperrt = gesichert.post("/api/anmelden", json={"passwort": PASSWORT})
    assert gesperrt.status_code == 429 and "Viertelstunde" in gesperrt.get_json()["fehler"]


def test_head_auf_die_anmeldeseite_ist_kein_fehlversuch(gesichert):
    assert gesichert.head("/anmelden").status_code == 200
    assert not anmeldung._fehlversuche


def test_fehler_in_der_schnittstelle_sind_json(client):
    antwort = client.get("/api/gibt-es-nicht")
    assert antwort.status_code == 404 and antwort.get_json() == {"fehler": "Das gibt es nicht."}
    assert client.get("/gibt-es-nicht").mimetype == "text/html"  # außerhalb der Schnittstelle bleibt es die Seite von Flask
    zu_gross = client.get(f"/api/themen/{2 ** 70}")
    assert zu_gross.status_code == 400 and zu_gross.get_json() == {"fehler": "Die Zahl ist zu groß."}
    antwort = client.post("/api/server")
    assert antwort.status_code == 405 and antwort.get_json() == {"fehler": "So geht das hier nicht."}


def test_dokument_fuer_die_inhaltansicht(app):
    with app.test_request_context():
        html = api.dokument(Markup("<p>Hallo</p>"))
        assert html.startswith("<!doctype html>") and "<p>Hallo</p>" in html and "css/saku.css" in html
        assert "&lt;script&gt;" in api.dokument("<script>") and "\n<script>\n</body>" not in api.dokument("<script>")  # nur Markup gilt als HTML
        assert api.dokument("") is None and api.dokument("  \n") is None and api.dokument(None) is None
        text = api.prosa("Es gilt $a^2$.\n\n| a | b |\n|---|---|\n| 1 | 2 |", formeln=True)
        assert '<div class="prosa">' in text and '<span class="formel">a^2</span>' in text and "<table>" in text
        assert api.prosa("") is None and api.prosa(None) is None
        aufgabe = api.baustein("keiko/_bausteine.html", "inhalt", "**fett**", [], "", "Demo")
        assert "<strong>fett</strong>" in aufgabe and "aufgabe-inhalt" in aufgabe


def test_gestalt_vergleich():
    assert gleiche_gestalt({"a": 1, "b": [{"c": "x"}]}, {"a": 2.5, "b": [{"c": "y"}, {"c": "z"}]})
    assert gleiche_gestalt({"a": None}, {"a": {"b": 1}}) and gleiche_gestalt({"a": []}, {"a": [1]})
    assert not gleiche_gestalt({"a": 1}, {"a": 1, "b": 2})  # Schlüssel fehlt
    assert not gleiche_gestalt({"a": 1}, {"a": "1"}) and not gleiche_gestalt({"a": True}, {"a": 1})
