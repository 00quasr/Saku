"""Schnittstelle der App für den Lernpfad (Michi): Pfad, Station und Mini-Test wie in der Web-Oberfläche, als JSON
(Demo-Daten, erfundene Aufgaben)."""

import re

from saku import db
from saku.web import create_app
from tests.api_hilfe import beispiel
from tests.demo_daten import anlegen
from tests.test_automatisch import JOIN, LAGER, RICHTIG, TEILWEISE, _anklickbar

HTMX = {"HX-Request": "true"}
# Bereiche, die der Wegweiser der App kennt (Ziel.swift)
BEREICHE = ("/fahrplan", "/keiko", "/rechnen", "/shiken", "/michi", "/niwa", "/sensei", "/einstellungen")
GESPERRT = ("Diese Station ist noch gesperrt. Schaffe zuerst den Mini-Test von Station 1: Projektmanagement. "
            "Üben kannst du die Teilaufgaben trotzdem jederzeit.")


def kennt_die_app(pfad: str) -> bool:
    ort = pfad.split("?")[0]
    return ort == "/" or any(ort.rstrip("/") == b or ort.startswith(b + "/") for b in BEREICHE)


def bestanden(con, *stationen: int) -> None:
    con.executemany("INSERT INTO stationstest (station_id, bestanden) VALUES (?, 1)", [(s,) for s in stationen])
    con.commit()


def test_lernpfad_mit_stand_stufe_und_fortschritt(client, con):
    bestanden(con, 1, 2)
    con.execute("INSERT INTO karte (teilaufgabe_id, status) VALUES (1, 'gruen'), (2, 'gruen'), (3, 'gruen'), (4, 'gelb')")
    con.commit()
    daten = beispiel(client.get("/api/michi"), "michi-pfad")
    assert daten["stand"] == "Station 4 von 7" and daten["leer"] is None
    assert [(s["position"], s["titel"], s["stand"], s["stand_text"], s["fortschritt"]) for s in daten["stationen"][:5]] == [
        (1, "Projektmanagement", "geschafft", "geschafft", "3 von 3 sicher"),
        (2, "Modellierung mit UML", "geschafft", "geschafft", "0 von 2 sicher"),
        (3, "Anforderungen", "leer", "ohne Teilaufgaben", "0 von 0 sicher"),  # nichts zu testen, zählt als geschafft
        (4, "Algorithmen", "aktuell", "du bist hier", "0 von 4 sicher"),
        (5, "Datenbanken", "gesperrt", "gesperrt", "0 von 4 sicher")]
    assert [(s["stufe"], s["stufe_zeichen"], s["stufe_wort"]) for s in daten["stationen"][:3]] == [
        ("bluete", "花", "Blüte"), ("keim", "芽", "Keim"), ("samen", "種", "Samen")]
    assert daten["stationen"][3]["ort"] == "Station 4 von 7"
    # dieselben Worte wie auf der Seite
    seite = client.get("/michi/").get_data(as_text=True)
    assert all(wort in seite for wort in ("Station 4 von 7", "← du bist hier", "ohne Teilaufgaben", "0 von 4 sicher"))

    bestanden(con, 4, 5, 6)
    assert client.get("/api/michi").get_json()["stand"] == "Alle 7 Stationen geschafft"


def test_ohne_lernpfad_sagt_der_pfad_warum(client, con):
    con.execute("DELETE FROM station")
    con.commit()
    assert client.get("/api/michi").get_json() == {"stationen": [], "stand": None, "leer": (
        "Noch gibt es keinen Lernpfad. Die Analyse legt ihn im Schritt lernpfad an. Üben kannst du trotzdem schon.")}
    con.execute("DELETE FROM teilaufgabe")
    con.commit()
    assert client.get("/api/michi").get_json()["leer"] == "Noch ist der Garten leer. Lege deine Prüfungen in data/pdfs und starte die Analyse."


def test_station_mit_einfuehrung_verweisen_und_stand_des_mini_tests(client, con):
    con.executemany("INSERT INTO rechenuebung (art, seed, richtig, felder_richtig, felder_gesamt) VALUES ('netzplan', 1, ?, 1, 1)",
                    [(r,) for r in (0, 1, 1, 0, 1, 1)])
    con.commit()
    daten = beispiel(client.get("/api/michi/1"), "michi-station")
    assert daten["station"]["titel"] == "Projektmanagement" and daten["station"]["stand"] == "aktuell" and daten["gesperrt_hinweis"] is None
    assert daten["einfuehrung_html"].startswith("<!doctype html>") and "<strong>Projektmanagement</strong>" in daten["einfuehrung_html"]
    thema = con.execute("SELECT id FROM thema WHERE name = 'Projektmanagement'").fetchone()[0]
    assert daten["themen"] == [{"id": thema, "name": "Projektmanagement", "ziel": f"/niwa/?thema={thema}"}]
    assert daten["ueben"] == f"/keiko/?thema={thema}"
    assert daten["rechentraining"][0] == {"titel": "Netzplan", "stand": "4 von 5 zuletzt richtig", "ziel": "/rechnen/netzplan"}
    assert daten["rechentraining"][1]["stand"] == "noch nicht gerechnet"
    assert daten["mini_test"] == {
        "text": "Bis zu fünf Teilaufgaben aus dieser Station. Ab 80 % der Punkte ist die Station geschafft, und die nächste wird frei.",
        "zuletzt": None, "offen": True, "laeuft": False,
        "hinweis": "Jeder Mini-Test wird nur einmal ausgewertet. Für einen weiteren Versuch startest du einen neuen."}
    verweise = [daten["ueben"], *(t["ziel"] for t in daten["themen"]), *(r["ziel"] for r in daten["rechentraining"])]
    assert len(verweise) >= 4 and all(kennt_die_app(v) for v in verweise)
    # die Seite sagt dasselbe
    seite = " ".join(client.get("/michi/1").get_data(as_text=True).split())
    assert daten["mini_test"]["text"] in seite and '<span class="zahl">4 von 5</span> zuletzt richtig' in seite

    gesperrt = client.get("/api/michi/2").get_json()
    assert gesperrt["gesperrt_hinweis"] == GESPERRT and gesperrt["mini_test"]["offen"] is False
    assert gesperrt["station"]["stand_text"] == "gesperrt"

    con.execute("UPDATE station SET einfuehrung = NULL WHERE id = 3")
    con.execute("UPDATE einstellung SET wert = '0.5' WHERE schluessel = 'stationstest_schwelle'")
    bestanden(con, 1, 2)
    leer = client.get("/api/michi/3").get_json()  # Anforderungen: ohne Teilaufgaben, zählt als geschafft
    assert "Für diese Station gibt es noch keine Einführung." in leer["einfuehrung_html"] and leer["ueben"] is None
    assert leer["mini_test"]["text"] == "Bis zu fünf Teilaufgaben aus dieser Station. Ab 50 % der Punkte ist die Station geschafft."
    assert [r["ziel"] for r in leer["rechentraining"]] == ["/rechnen/usecase"]

    fehlt = client.get("/api/michi/99")
    assert fehlt.status_code == 404 and fehlt.get_json() == {"fehler": "Das gibt es nicht."}


def test_mini_test_oeffnen_und_wieder_laden(client, con):
    _anklickbar(con)
    daten = beispiel(client.get("/api/michi/1/test"), "michi-test")
    assert daten["station"]["titel"] == "Projektmanagement" and daten["leer"] is None and daten["anleitung"].startswith("Anklickbare Teilaufgaben")
    aufgaben = {a["teilaufgabe"]["id"]: a for a in daten["aufgaben"]}
    assert set(aufgaben) == {1, 2, 3}
    # anklickbar prüft Saku, die Lösung kommt erst mit dem Prüfen; Freitext deckt man selbst auf
    assert (aufgaben[1]["art"], aufgaben[1]["loesung_html"], aufgaben[1]["teilaufgabe"]["pruefbar"]) == ("pruefen", None, True)
    assert aufgaben[1]["hinweis"] == aufgaben[2]["hinweis"] == "Ohne Prüfen wertet Saku die Antwort beim Auswerten selbst aus."
    assert aufgaben[1]["teilaufgabe"]["antwort"]["art"] == "einfach" and aufgaben[2]["teilaufgabe"]["antwort"]["art"] == "zahl"
    assert (aufgaben[3]["art"], aufgaben[3]["hinweis"]) == ("vergleichen", "Saku gleicht Stichpunkte ab, die Punkte vergibst du.")
    assert aufgaben[3]["loesung_html"].startswith("<!doctype html>") and aufgaben[3]["teilaufgabe"]["pruefbar"] is False
    offen = "SELECT id, station_id, beendet_am, punkte_moeglich FROM stationstest"
    zeilen = [tuple(z) for z in con.execute(offen)]
    assert [z[1:] for z in zeilen] == [(1, None, None)]

    # die App lädt neu (Reiter gewechselt, Ansicht verworfen): derselbe Test, dieselben Teilaufgaben, kein neuer
    for _ in range(3):
        wieder = client.get("/api/michi/1/test").get_json()
        assert [a["teilaufgabe"]["id"] for a in wieder["aufgaben"]] == [a["teilaufgabe"]["id"] for a in daten["aufgaben"]]
    assert [tuple(z) for z in con.execute(offen)] == zeilen
    assert client.get("/api/michi/1").get_json()["mini_test"]["laeuft"] is True
    assert client.get("/api/michi/4").get_json()["mini_test"]["laeuft"] is False

    gesperrt = client.get("/api/michi/2/test")
    assert gesperrt.status_code == 400 and gesperrt.get_json() == {"fehler": GESPERRT}
    assert client.get("/api/michi/99/test").status_code == 404


def test_mini_test_ohne_teilaufgaben_mit_punkten(client, con):
    con.execute("UPDATE teilaufgabe SET punkte = 0 WHERE id IN (1, 2, 3)")
    con.commit()
    daten = client.get("/api/michi/1/test").get_json()
    assert daten["aufgaben"] == [] and daten["leer"].startswith("Diese Station hat noch keine Teilaufgaben mit Punkten.")
    assert daten["leer"] in client.get("/michi/1/test").get_data(as_text=True)
    assert con.execute("SELECT COUNT(*) FROM stationstest").fetchone()[0] == 0  # nichts geöffnet
    assert client.get("/api/michi/1").get_json()["mini_test"]["laeuft"] is False


def test_teilaufgabe_pruefen_belegt_die_punkte_vor(client, con):
    _anklickbar(con)
    daten = beispiel(client.post("/api/michi/1/test/1/pruefen", json={"eingabe": {"wahl": ["B"]}}), "michi-pruefung")
    assert (daten["punkte"], daten["hinweis"], daten["fehler"], daten["abgleich_html"]) == (6, "automatisch bewertet", False, None)
    assert daten["marken"] == [{"wert": "A", "richtig": None, "hinweis": None}, {"wert": "B", "richtig": True, "hinweis": None}]
    assert daten["loesung_html"].startswith("<!doctype html>")
    falsch = client.post("/api/michi/1/test/2/pruefen", json={"eingabe": {"zahl": "12"}}).get_json()
    assert falsch["punkte"] == 0 and falsch["marken"] == [{"wert": "zahl", "richtig": False, "hinweis": "Richtig: 1024"}]
    # dieselben Punkte wie im Formular der Seite
    seite = client.post("/michi/1/test/1/pruefen", data={"antwort-1-wahl": "B"}, headers=HTMX).get_data(as_text=True)
    assert re.search(r'id="punkte-1"[^>]*value="6"', seite) and "automatisch bewertet" in seite

    # Freitext: nur die Lösung, mit eigener Antwort dazu der Stichpunkt-Abgleich; Punkte vergibt man selbst
    whitebox = con.execute("SELECT id FROM teilaufgabe WHERE text LIKE '%Whitebox%'").fetchone()[0]
    frei = client.post(f"/api/michi/6/test/{whitebox}/pruefen", json={"eingabe": {"text": "Anweisungsüberdeckung und Pfadüberdeckung"}}).get_json()
    assert (frei["punkte"], frei["hinweis"], frei["fehler"], frei["marken"]) == (None, None, False, None)
    assert "Stichpunkte: 1 von 2 erkannt" in " ".join(frei["abgleich_html"].split()) and frei["loesung_html"]
    ohne = client.post(f"/api/michi/6/test/{whitebox}/pruefen", json={}).get_json()
    assert ohne["abgleich_html"] is None and ohne["loesung_html"]

    # SQL mit Sandbox: Hinweise zum Ergebnis; läuft die Anweisung nicht, 0 Punkte mit der Meldung
    teilweise = client.post(f"/api/michi/5/test/{LAGER}/pruefen", json={"eingabe": {"text": TEILWEISE}}).get_json()
    assert (teilweise["punkte"], teilweise["hinweis"], teilweise["marken"]) == (4, "automatisch bewertet: 1 Zeile fehlt.", None)
    kaputt = client.post(f"/api/michi/5/test/{LAGER}/pruefen", json={"eingabe": {"text": "SELEC 1"}}).get_json()
    assert kaputt["punkte"] == 0 and kaputt["fehler"] is True and kaputt["hinweis"].startswith("0 Punkte vorbelegt: SQLite meldet")

    con.execute("DELETE FROM sql_sandbox WHERE aufgabe_id = (SELECT aufgabe_id FROM teilaufgabe WHERE id = ?)", (JOIN,))
    con.commit()
    nichts = client.post(f"/api/michi/5/test/{JOIN}/pruefen", json={"eingabe": {"text": "SELECT 1"}})
    assert nichts.status_code == 400 and nichts.get_json() == {"fehler": "Die Anfrage ist ungültig."}  # ohne Sandbox: nur selbst bewerten
    assert client.post("/api/michi/1/test/999/pruefen", json={}).status_code == 404
    assert client.post("/api/michi/99/test/1/pruefen", json={}).status_code == 404
    assert con.execute("SELECT COUNT(*) FROM stationstest").fetchone()[0] == 0  # Prüfen öffnet und wertet nichts


def test_mini_test_schreibt_wie_die_web_oberflaeche(tmp_path):
    """Dieselben Schritte über die Schnittstelle und über die Formulare: öffnen, eine Teilaufgabe prüfen, auswerten, noch
    einmal schicken. Danach stehen dieselben Zeilen in Stationstest, Bewertung und Karte."""
    def frisch(name: str):
        (tmp_path / name).mkdir()
        anlegen(tmp_path / name)
        con = db.verbinden(tmp_path / name / "saku.db")
        _anklickbar(con)
        app = create_app(tmp_path / name)
        app.config["TESTING"] = True
        return app.test_client(), con

    # 1 a nicht geprüft und richtig: Saku wertet selbst aus (6); 1 b geprüft, falsch, selbst auf 2 gesetzt; 1 c selbst 8
    app, con_app = frisch("app")
    assert len(app.get("/api/michi/1/test").get_json()["aufgaben"]) == 3
    assert app.post("/api/michi/1/test/2/pruefen", json={"eingabe": {"zahl": "12"}}).get_json()["punkte"] == 0
    antworten = [{"id": 1, "eingabe": {"wahl": ["B"]}, "punkte": None}, {"id": 2, "eingabe": {"zahl": "12"}, "punkte": 2},
                 {"id": 3, "eingabe": {"text": "Meine Antwort"}, "punkte": 8.0}]
    ergebnis = beispiel(app.post("/api/michi/1/test", json={"antworten": antworten}), "michi-ergebnis")
    assert ergebnis == {
        "bestanden": True, "titel": "Station geschafft.", "punkte": "16 von 18 Punkten · 89 %", "noetig": "nötig: 80 %",
        "text": "Station 2 ist jetzt frei.",
        "weiter": [{"titel": "Weiter zu Modellierung mit UML", "pfad": "/michi/2"}, {"titel": "Zum Lernpfad", "pfad": "/michi/"}]}
    # nur einmal auswertbar: noch einmal geschickt kommt das Ergebnis von eben, gezählt wird nichts
    nochmal = app.post("/api/michi/1/test", json={"antworten": [a | {"punkte": 0} for a in antworten]})
    assert nochmal.get_json() == ergebnis

    web, con_web = frisch("web")
    assert len(re.findall(r'name="teilaufgabe" value="(\d+)"', web.get("/michi/1/test").get_data(as_text=True))) == 3
    web.post("/michi/1/test/2/pruefen", data={"antwort-2-zahl": "12"}, headers=HTMX)
    formular = {"teilaufgabe": ["1", "2", "3"], "antwort-1-wahl": "B", "antwort-2-zahl": "12", "punkte-2": "2", "antwort-3": "Meine Antwort",
                "punkte-3": "8"}
    seite = web.post("/michi/1/test", data=formular, headers=HTMX).get_data(as_text=True)
    web.post("/michi/1/test", data=formular | {"punkte-2": "0", "punkte-3": "0"}, headers=HTMX)
    # dieselben Sätze und Ziele wie in der App
    assert all(satz in seite for satz in (ergebnis["titel"], ergebnis["punkte"], f"({ergebnis['noetig']})", ergebnis["text"]))
    assert all(f'href="{w["pfad"]}">{w["titel"]}' in seite for w in ergebnis["weiter"])

    def lernstand(con) -> list:
        return [tuple(z) for sql in (
            "SELECT station_id, beendet_am IS NULL, punkte_erreicht, punkte_moeglich, bestanden FROM stationstest ORDER BY id",
            "SELECT teilaufgabe_id, ergebnis, quelle, antwort, punkte, dauer_s FROM bewertung ORDER BY teilaufgabe_id",
            "SELECT teilaufgabe_id, status, serie, markiert, faellig_am IS NULL FROM karte ORDER BY teilaufgabe_id") for z in con.execute(sql)]

    assert lernstand(con_app) == lernstand(con_web)
    assert lernstand(con_app)[0] == (1, 0, 16.0, 18.0, 1) and len(lernstand(con_app)) == 7  # ein Test, drei Bewertungen, drei Karten
    con_app.close()
    con_web.close()


def test_nach_dem_auswerten_ist_die_naechste_station_frei(client, con):
    _anklickbar(con)
    nie = client.post("/api/michi/1/test", json={"antworten": [{"id": 1, "punkte": 6}]})
    assert nie.status_code == 400 and nie.get_json() == {"fehler": "Die Anfrage ist ungültig."}  # nie geöffnet
    ids = [a["teilaufgabe"]["id"] for a in client.get("/api/michi/1/test").get_json()["aufgaben"]]
    keine_zahl = client.post("/api/michi/1/test", json={"antworten": [{"id": 1, "punkte": "viel"}]})
    assert keine_zahl.status_code == 400 and client.get("/api/michi/1").get_json()["mini_test"]["laeuft"] is True

    # 0 Punkte sind eine Angabe: die richtige Auswahl bei 1 a zählt dann nicht von selbst
    durchgefallen = client.post("/api/michi/1/test", json={"antworten": [
        {"id": i, "eingabe": {"wahl": ["B"]}, "punkte": 0} for i in ids]}).get_json()
    thema = con.execute("SELECT id FROM thema WHERE name = 'Projektmanagement'").fetchone()[0]
    assert durchgefallen == {
        "bestanden": False, "titel": "Noch nicht.", "punkte": "0 von 18 Punkten · 0 %", "noetig": "nötig: 80 %",
        "text": "Übe die Teilaufgaben dieser Station und versuch es dann noch einmal.",
        "weiter": [{"titel": "Jetzt üben", "pfad": f"/keiko/?thema={thema}"}, {"titel": "Noch einmal", "pfad": "/michi/1/test"}]}
    assert all(kennt_die_app(w["pfad"]) for w in durchgefallen["weiter"])
    station = client.get("/api/michi/1").get_json()
    assert station["mini_test"]["zuletzt"] == "Zuletzt: 0 von 18 Punkten · noch nicht bestanden" and station["mini_test"]["laeuft"] is False
    assert client.get("/api/michi/2/test").status_code == 400  # die nächste bleibt gesperrt
    assert con.execute("SELECT status FROM karte WHERE teilaufgabe_id = 1").fetchone()[0] == "rot"

    # „Noch einmal“ öffnet einen neuen Test; ohne Punkte und ohne Prüfen wertet Saku die anklickbaren selbst aus
    assert sorted(a["teilaufgabe"]["id"] for a in client.get("/api/michi/1/test").get_json()["aufgaben"]) == sorted(ids)
    geschafft = client.post("/api/michi/1/test", json={"antworten": [
        {"id": 1, "eingabe": {"wahl": ["B"]}}, {"id": 2, "eingabe": {"zahl": "1.024"}}, {"id": 3, "punkte": 7.5}]}).get_json()
    assert (geschafft["bestanden"], geschafft["punkte"]) == (True, "17,5 von 18 Punkten · 97 %")
    assert all(kennt_die_app(w["pfad"]) for w in geschafft["weiter"])
    pfad = client.get("/api/michi").get_json()
    assert pfad["stand"] == "Station 2 von 7" and [s["stand"] for s in pfad["stationen"][:2]] == ["geschafft", "aktuell"]
    assert client.get("/api/michi/2/test").status_code == 200
    assert con.execute("SELECT COUNT(*) FROM bewertung WHERE quelle = 'stationstest'").fetchone()[0] == 6


def test_letzte_station_schliesst_den_pfad(client, con):
    con.execute("DELETE FROM station WHERE id = 7")
    bestanden(con, 1, 2, 4, 5)
    t_id = client.get("/api/michi/6/test").get_json()["aufgaben"][0]["teilaufgabe"]["id"]
    ergebnis = client.post("/api/michi/6/test", json={"antworten": [{"id": t_id, "punkte": 6}]}).get_json()
    assert ergebnis["text"] == "Das war die letzte Station. Der ganze Pfad ist geschafft."
    assert ergebnis["weiter"] == [{"titel": "Zum Lernpfad", "pfad": "/michi/"}]
    assert client.get("/api/michi").get_json()["stand"] == "Alle 6 Stationen geschafft"


def test_kaputte_eingaben_ohne_absturz(client):
    """Was auch immer die App schickt: geprüft oder abgelehnt, nie Fehler 500."""
    for rumpf in ([], {"eingabe": 5}, {"eingabe": {"wahl": "B", "position": [1], "text": ["x"]}}):
        assert client.post("/api/michi/1/test/1/pruefen", json=rumpf).status_code == 200
    client.get("/api/michi/1/test")
    for rumpf in ({"antworten": [{"id": 10 ** 30}]}, {"antworten": [{"id": 1, "punkte": [1]}]}, {"antworten": [{"id": 1, "punkte": True}]},
                  {"antworten": [{"id": 1, "punkte": 1e400}]}, {"antworten": [{"id": 1, "eingabe": "x", "punkte": "nan"}]}):
        antwort = client.post("/api/michi/1/test", json=rumpf)
        assert antwort.status_code == 400 and "fehler" in antwort.get_json(), rumpf
    assert client.get("/api/michi/1").get_json()["mini_test"]["laeuft"] is True  # nichts davon hat den Test verbraucht
    # ohne Antworten ausgewertet wie ein leeres Formular im Web: nichts erreicht
    assert client.post("/api/michi/1/test", json={"antworten": 5}).get_json()["punkte"] == "0 von 0 Punkten · 0 %"
    assert client.post("/api/michi/1/test", json=[]).get_json()["titel"] == "Noch nicht."
