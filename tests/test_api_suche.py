"""Schnittstelle der App für die Suche: Treffer wie die Befehlspalette, jeder mit einem Ziel, das die App kennt (Demo-Daten)."""

import pytest

from saku.sensei import vektoren
from saku.web.routen.api.suche import IN_DER_APP
from tests.api_hilfe import beispiel
from tests.test_niwa import thema_id


def treffer(daten: dict, gruppe: str) -> list[dict]:
    return next((g["treffer"] for g in daten["gruppen"] if g["titel"] == gruppe), [])


def test_treffer_wie_die_befehlspalette_dazu_begriffe(client, con):
    db = thema_id(con, "Datenbanken")
    b = con.execute("INSERT INTO begriff (name, slug) VALUES ('Datensatz', 'datensatz')").lastrowid
    con.execute("INSERT INTO teilaufgabe_begriff (teilaufgabe_id, begriff_id) SELECT teilaufgabe_id, ? FROM v_zuordnung WHERE thema_id = ?", (b, db))
    con.execute("INSERT INTO begriff (name, slug) VALUES ('Datenträger', 'datentraeger')")  # kam nie dran: kein Treffer
    con.commit()
    daten = beispiel(client.get("/api/suche?q=daten"), "suche")
    assert daten["q"] == "daten" and daten["hinweis"] is None
    assert [g["titel"] for g in daten["gruppen"]] == ["Themen", "Fachbegriffe", "Teilaufgaben", "Befehle"]
    # Themen und Begriffe führen in die Notiz (die App öffnet sie im eigenen Bereich), nicht gleich ins Üben
    assert treffer(daten, "Themen") == [{"art": "thema", "titel": "Datenbanken", "untertitel": "Thema", "ziel": f"/niwa/?thema={db}", "status": None}]
    assert treffer(daten, "Fachbegriffe") == [{"art": "begriff", "titel": "Datensatz", "untertitel": "4 Fundstellen",
                                               "ziel": f"/niwa/?begriff={b}", "status": None}]
    aufgabe = treffer(daten, "Teilaufgaben")[0]
    assert aufgabe["art"] == "teilaufgabe" and aufgabe["status"] == "neu" and " · Aufgabe " in aufgabe["titel"]
    assert aufgabe["ziel"].startswith("/keiko/?teilaufgabe=") and aufgabe["untertitel"]
    befehle = treffer(daten, "Befehle")  # hier die Rechenarten rund um Daten
    assert befehle and all(t["art"] == "befehl" and t["ziel"].startswith("/rechnen/") and t["status"] is None for t in befehle)
    assert treffer(client.get("/api/suche?q=einstell").get_json(), "Befehle") == [
        {"art": "befehl", "titel": "Einstellungen", "untertitel": None, "ziel": "/einstellungen", "status": None}]
    assert treffer(client.get("/api/suche?q=lehrplan").get_json(), "Seiten") == [
        {"art": "seite", "titel": "Lehrplan", "untertitel": "Themen", "ziel": "/niwa/#lehrplan-titel", "status": None}]


@pytest.mark.parametrize("q", ["", "daten", "analyse", "seiten", "dunkel", "ap1", "rechnen", "prüfung", "sensei", "einführung", "fahrplan", "üb"])
def test_jedes_ziel_kennt_die_app(client, q):
    """Die App macht aus dem Ziel einen Bereich (Ziel.swift): Was dort keinen hat, darf nicht als Treffer kommen."""
    daten = client.get("/api/suche", query_string={"q": q}).get_json()
    ziele = [t["ziel"] for g in daten["gruppen"] for t in g["treffer"]]
    assert all(z.startswith("/") and z.split("?")[0].split("#")[0].strip("/").split("/")[0] in IN_DER_APP for z in ziele), ziele
    assert all(g["treffer"] for g in daten["gruppen"])  # keine leeren Gruppen


def test_ohne_entsprechung_in_der_app_kein_treffer(client):
    web = client.get("/suche/", query_string={"q": "heatmap"}).get_data(as_text=True)
    assert 'href="/bunseki/?reiter=heatmap"' in web  # die Befehlspalette im Browser findet die Analyse
    assert client.get("/api/suche?q=heatmap").get_json()["gruppen"] == []
    assert "Farbschema dunkel" in client.get("/suche/", query_string={"q": "dunkel"}).get_data(as_text=True)
    assert client.get("/api/suche?q=dunkel").get_json()["gruppen"] == []  # Befehle, die eine Einstellung umschalten, haben kein Ziel


def test_ohne_anfrage_und_nichts_gefunden(client):
    start = client.get("/api/suche").get_json()
    assert [g["titel"] for g in start["gruppen"]] == ["Befehle", "Bereiche"] and start["hinweis"] is None
    assert [t["titel"] for t in treffer(start, "Bereiche")] == ["Heute", "Lernpfad", "Üben", "Rechnen", "Prüfung", "Themen"]  # ohne Analyse
    leer = client.get("/api/suche?q=xyzxyz").get_json()
    assert leer == {"q": "xyzxyz", "gruppen": [], "hinweis": "Nichts gefunden für „xyzxyz“. Versuch einen Wortteil, etwa „netz“."}


def test_ohne_modell_bleibt_die_volltextsuche(client, con, monkeypatch):
    """Liegen Vektoren vor, aber das Modell fehlt (wie im Netz oder im Test), sucht die App wie das Web nur im Volltext."""
    con.execute("INSERT INTO vektor (art, id, daten) VALUES ('teilaufgabe', 1, ?)", (b"\x00" * 16,))
    con.commit()
    vektoren._cache.clear()
    monkeypatch.setattr(vektoren, "modell", lambda: None)
    titel = [t["titel"] for t in treffer(client.get("/api/suche?q=netzplan").get_json(), "Teilaufgaben")]
    assert titel == ["Sommer 2023 · Aufgabe 1 a"]
