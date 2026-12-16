"""Schnittstelle der App für die Einstellungen: dieselben Felder und Prüfer wie die Seite (Demo-Daten)."""

from datetime import date, timedelta

import pytest

from saku import db
from saku.lernen.tagesziel import ihk_termine
from tests.api_hilfe import beispiel


def _sende(client, schluessel: str, wert):
    return client.post(f"/api/einstellungen/{schluessel}", json={"wert": wert})


def test_einstellungen_lesen(client):
    daten = beispiel(client.get("/api/einstellungen"), "einstellungen")
    assert daten["beruf"] == "1201" and daten["berufe"][1] == {"wert": "1202", "name": "Systemintegration"}
    assert daten["teil"] == "AP2" and [t["wert"] for t in daten["teile"]] == ["AP1", "AP2"]
    ap2, ap1 = daten["termine"]  # der gewählte Prüfungsteil zuerst
    assert ap2 == {"schluessel": "pruefungstermin", "teil": "AP2", "gewaehlt": True, "info": "Noch 60 Tage.",
                   "datum": (date.today() + timedelta(days=60)).isoformat(), "vorschlaege": ihk_termine("AP2")}
    assert (ap1["schluessel"], ap1["gewaehlt"], ap1["datum"]) == ("pruefungstermin_ap1", False, None)
    assert ap1["info"] in client.get("/einstellungen").get_data(as_text=True)
    assert (daten["puffer_tage"], daten["stationstest_schwelle"], daten["rechnen_ziel"]) == (7, 0.8, 5)
    assert daten["farbschema"] == "dunkel" and [f["wert"] for f in daten["farbschemas"]] == ["system", "hell", "dunkel"]


def test_einstellungen_speichern(client, con):
    daten = _sende(client, "farbschema", "hell").get_json()
    assert daten == client.get("/api/einstellungen").get_json() and daten["farbschema"] == "hell"  # die Antwort ist der neue Stand
    assert client.get("/api/server").get_json()["farbschema"] == "hell"
    assert _sende(client, "puffer_tage", 10).get_json()["puffer_tage"] == 10  # Zahlen gehen auch als Zahl
    assert _sende(client, "stationstest_schwelle", "0.65").get_json()["stationstest_schwelle"] == 0.65
    assert _sende(client, "rechnen_ziel", 0).get_json()["rechnen_ziel"] == 0 and db.einstellung(con, "rechnen_ziel") == "0"
    ohne = _sende(client, "pruefungstermin", "").get_json()["termine"][0]
    assert ohne["datum"] is None and ohne["info"] == "Noch kein Termin: Saku plant dann ein festes Tagesziel."

    daten = _sende(client, "beruf", "1202").get_json()
    assert daten["beruf"] == "1202" and con.execute("SELECT pfad FROM v_umfang").fetchone()[0] == "AP2-1202"
    daten = _sende(client, "teil", "AP1").get_json()
    assert daten["teil"] == "AP1" and [(t["teil"], t["gewaehlt"]) for t in daten["termine"]] == [("AP1", True), ("AP2", False)]


@pytest.mark.parametrize("schluessel, wert", [
    ("puffer_tage", 99), ("puffer_tage", "viele"), ("stationstest_schwelle", 0.2), ("rechnen_ziel", -1), ("farbschema", "pink"),
    ("beruf", "x"), ("teil", "AP3"), ("pruefungstermin", "bald"), ("puffer_tage", True), ("puffer_tage", [7]), ("puffer_tage", None)])
def test_ungueltige_werte_aendern_nichts(client, con, schluessel, wert):
    vorher = client.get("/api/einstellungen").get_json()
    antwort = _sende(client, schluessel, wert)
    assert antwort.status_code == 400 and antwort.get_json() == {"fehler": "Dieser Wert ist hier nicht erlaubt."}
    assert client.get("/api/einstellungen").get_json() == vorher


def test_unbekannte_einstellung_und_kaputter_rumpf(client):
    antwort = _sende(client, "gibt_es_nicht", "1")
    assert antwort.status_code == 404 and antwort.get_json() == {"fehler": "Diese Einstellung gibt es nicht."}
    assert client.post("/api/einstellungen/puffer_tage", json=["7"]).status_code == 400
    assert client.post("/api/einstellungen/puffer_tage", data="kein JSON").status_code == 400
