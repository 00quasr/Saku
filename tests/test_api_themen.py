"""Schnittstelle der App für Themen (Niwa): Gliederung als Baum, Notizen zu Thema, Begriff und Lernfeld (Demo-Daten, erfunden)."""

import pytest

from tests.api_hilfe import beispiel
from tests.test_niwa import begriffe_anlegen, thema_id


def lernfeld_anlegen(con, thema: str, stunden: int | None = None) -> int:
    lf = con.execute("INSERT INTO lernfeld (nummer, titel, jahr, stunden) VALUES ('5', 'Daten verwalten', 2, ?)", (stunden,)).lastrowid
    con.execute("INSERT INTO thema_lernfeld (thema_id, lernfeld_id) VALUES (?, ?)", (thema_id(con, thema), lf))
    con.commit()
    return lf


def sicher(con, thema: str) -> None:
    """Alle Teilaufgaben des Themas sitzen: Es steht in voller Blüte."""
    con.execute("INSERT INTO karte (teilaufgabe_id, status) SELECT teilaufgabe_id, 'gruen' FROM v_zuordnung WHERE thema_id = ?",
                (thema_id(con, thema),))
    con.commit()


def knoten(baum: list, name: str) -> dict:
    """Das Thema mit diesem Namen, wo immer es in der Gliederung hängt."""
    for k in baum:
        if k["name"] == name:
            return k
        if (tiefer := knoten(k["kinder"], name)):
            return tiefer
    return {}


def test_gliederung_als_baum_mit_stufe_lernstand_und_gewicht(client, con):
    lf = lernfeld_anlegen(con, "Datenbanken")
    sicher(con, "Qualitätssicherung")
    daten = beispiel(client.get("/api/themen"), "themen")
    assert [b["name"] for b in daten["bereiche"]] == ["Planen eines Softwareproduktes", "Entwicklung und Umsetzung von Algorithmen",
                                                      "Wirtschafts- und Sozialkunde"]
    assert {b["art"] for b in daten["bereiche"]} == {"bereich"}
    db = knoten(daten["bereiche"], "Datenbanken")
    assert db["id"] == thema_id(con, "Datenbanken") and db["art"] == "thema"
    assert (db["stufe"], db["stufe_zeichen"], db["stufe_wort"]) == ("samen", "種", "Samen")
    assert db["lernstand"] == "0 % sicher" and db["gewicht"] == "32 Punkte · 33,3 % aller Punkte"
    assert [(u["name"], u["art"], u["kinder"]) for u in db["kinder"]] == [("SQL", "unterthema", []), ("Normalisierung", "unterthema", []),
                                                                         ("ER-Modell", "unterthema", [])]
    bluete = knoten(daten["bereiche"], "Qualitätssicherung")
    assert (bluete["stufe_zeichen"], bluete["stufe_wort"], bluete["lernstand"]) == ("花", "Blüte", "100 % sicher")
    assert knoten(daten["bereiche"], "Arbeitsrecht")["gewicht"] == "Kam in den Prüfungen noch nicht dran."  # nie geprüft, steht trotzdem da
    assert daten["lernfelder"] == [{"id": lf, "name": "LF5 Daten verwalten", "untertitel": "2. Jahr · 1 Thema · 4 Teilaufgaben"}]


def test_garten_blueht_auch_in_der_app_nur_einmal(client, con):
    bluehend = lambda: [k["name"] for b in client.get("/api/themen").get_json()["bereiche"] for k in b["kinder"] if k["aufgeblueht"]]
    assert bluehend() == []  # erster Besuch: nur merken
    sicher(con, "Qualitätssicherung")
    assert bluehend() == ["Qualitätssicherung"]
    assert bluehend() == []


def test_leerer_garten(client, con):
    con.execute("UPDATE einstellung SET wert = 'AP1' WHERE schluessel = 'teil'")
    con.commit()
    assert client.get("/api/themen").get_json() == {"bereiche": [], "lernfelder": []}


def test_notiz_zum_thema(client, con):
    uml = thema_id(con, "Modellierung mit UML")
    lf = lernfeld_anlegen(con, "Modellierung mit UML")
    b = con.execute("INSERT INTO begriff (name, slug) VALUES ('Assoziation', 'assoziation')").lastrowid
    con.execute("INSERT INTO teilaufgabe_begriff (teilaufgabe_id, begriff_id) SELECT teilaufgabe_id, ? FROM v_zuordnung WHERE thema_id = ?", (b, uml))
    con.execute("UPDATE thema SET beschreibung = ? WHERE id = ?",
                ("### Kern\n\n| Zeichen | Bedeutung |\n|---|---|\n| Raute | Aggregation |\n\nSo kam es dran: [T4]", uml))
    con.executemany("INSERT INTO thema_voraussetzung (thema_id, voraussetzung_id) VALUES (?, ?)",
                    [(uml, thema_id(con, "Anforderungen")), (thema_id(con, "Algorithmen"), uml)])
    sicher(con, "Sequenzdiagramm")  # 6 der 16 Punkte sitzen
    daten = beispiel(client.get(f"/api/themen/{uml}"), "themen_notiz")
    assert daten["name"] == "Modellierung mit UML" and daten["art"] == "thema"
    assert (daten["stufe"], daten["stufe_zeichen"], daten["stufe_wort"]) == ("keim", "芽", "Keim")
    assert daten["kennzahlen"] == "38 % sicher · 16 Punkte in den Prüfungen"
    assert daten["lernstand"] == [{"status": "gruen", "anteil": 0.375, "text": "6 Punkte"}, {"status": "gelb", "anteil": 0, "text": "0 Punkte"},
                                  {"status": "rot", "anteil": 0, "text": "0 Punkte"}, {"status": "neu", "anteil": 0.625, "text": "10 Punkte"}]
    assert daten["ueben"] == f"/keiko/?thema={uml}" and daten["rechnen"] == {"titel": "Klassendiagramm", "ziel": "/rechnen/klassen"}
    # die Wissensseite als Dokument: Tabelle gesetzt, [T4] ist ein Link ins Üben
    assert daten["beschreibung_html"].startswith("<!doctype html>") and "<table>" in daten["beschreibung_html"]
    assert '<a class="quelle" href="/keiko/?teilaufgabe=4">Sommer 2023 · Aufgabe 2 a</a>' in daten["beschreibung_html"]
    assert [(u["name"], u["stufe_wort"]) for u in daten["unterthemen"]] == [("Klassendiagramm", "Samen"), ("Sequenzdiagramm", "Blüte")]
    assert daten["lernfelder"] == [{"id": lf, "name": "LF5 Daten verwalten"}] and daten["begriffe"] == [{"id": b, "name": "Assoziation"}]
    assert [v["name"] for v in daten["voraussetzungen"]] == ["Anforderungen"] and [f["name"] for f in daten["folgen"]] == ["Algorithmen"]
    assert daten["teilaufgaben"] == [
        {"teilaufgabe_id": 4, "titel": "Sommer 2023 · Aufgabe 2 a", "status": "neu", "punkte": "10 P.",
         "auszug": "Erstellen Sie ein UML-Klassendiagramm für Kunde und Bestellung.", "ziel": "/keiko/?teilaufgabe=4"},
        {"teilaufgabe_id": 5, "titel": "Sommer 2023 · Aufgabe 2 b", "status": "gruen", "punkte": "6 P.",
         "auszug": "Zeichnen Sie ein Sequenzdiagramm für den Login.", "ziel": "/keiko/?teilaufgabe=5"}]


def test_thema_ohne_wissensseite_und_voraussetzungen_der_unterthemen(client, con):
    sql, normal = thema_id(con, "SQL"), thema_id(con, "Normalisierung")
    daten = client.get(f"/api/themen/{normal}").get_json()
    assert daten["beschreibung_html"] is None and daten["unterthemen"] == [] and daten["art"] == "unterthema"
    assert daten["voraussetzungen"] == [{"id": sql, "name": "SQL"}] and daten["folgen"] == []
    assert client.get(f"/api/themen/{sql}").get_json()["folgen"] == [{"id": normal, "name": "Normalisierung"}]
    sicher(con, "Normalisierung")
    assert client.get(f"/api/themen/{normal}").get_json()["kennzahlen"] == "100 % sicher · 10 Punkte in den Prüfungen"


def test_notiz_zum_begriff(client, con):
    fremd = begriffe_anlegen(con)
    ohne = client.get(f"/api/begriffe/{fremd}").get_json()
    assert ohne["erklaerung_html"] is None  # Sensei erklärt erst auf Wunsch, die Schnittstelle ruft keine KI auf
    con.execute("UPDATE begriff SET erklaerung = 'Verweist auf einen **Primärschlüssel**.' WHERE id = ?", (fremd,))
    con.commit()
    daten = beispiel(client.get(f"/api/begriffe/{fremd}"), "begriff")
    assert daten["name"] == "Fremdschlüssel" and daten["kennzahlen"] == "2 Fundstellen in den Prüfungen"
    assert "<strong>Primärschlüssel</strong>" in daten["erklaerung_html"] and "sensei-blase" in daten["erklaerung_html"]
    assert daten["verwandt"] == [{"id": fremd - 1, "name": "Primärschlüssel"}]
    assert daten["themen"] and all(set(t) == {"id", "name"} for t in daten["themen"])
    assert len(daten["fundstellen"]) == 2 and daten["fundstellen"][0]["ziel"].startswith("/keiko/?teilaufgabe=")


def test_notiz_zum_lernfeld(client, con):
    lf = lernfeld_anlegen(con, "Datenbanken", stunden=80)
    daten = beispiel(client.get(f"/api/lernfelder/{lf}"), "lernfeld")
    assert daten["name"] == "Daten verwalten" and daten["etikett"] == "Lernfeld 5 · 2. Ausbildungsjahr"
    assert daten["kennzahlen"] == "80 Unterrichtsstunden · 4 Teilaufgaben in den Prüfungen"
    assert daten["themen"] == [{"id": thema_id(con, "Datenbanken"), "name": "Datenbanken", "untertitel": "4 Teilaufgaben · 2 Termine"}]
    con.execute("UPDATE lernfeld SET stunden = NULL")
    con.commit()
    assert client.get(f"/api/lernfelder/{lf}").get_json()["kennzahlen"] == "4 Teilaufgaben in den Prüfungen"  # kein „None Unterrichtsstunden“


@pytest.mark.parametrize("pfad", ["themen/9999", "begriffe/9999", "lernfelder/9999"])
def test_unbekannte_notiz_ist_ein_fehler_als_json(client, pfad):
    antwort = client.get(f"/api/{pfad}")
    assert antwort.status_code == 404 and antwort.get_json() == {"fehler": "Das gibt es nicht."}
