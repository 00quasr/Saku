"""Schnittstelle für die iOS-App, Bereich Prüfung (/api/shiken, docs/API.md): Übersicht mit Hochrechnung, Simulation und
WiSo-Schnelltest, Auswertung. Dieselben Funktionen, Sätze und Zeilen in der Datenbank wie in der Web-Oberfläche. Nur
erfundene Aufgaben."""

import json
import random

import pytest

from saku import db
from saku.lernen import simulation
from saku.web import create_app
from tests.api_hilfe import beispiel
from tests.demo_daten import _wahl, anlegen

ALGORITHMEN = "Entwicklung und Umsetzung von Algorithmen"
TEILWEISE = "SELECT lager_id, COUNT(*) FROM artikel WHERE lager_id IS NOT NULL GROUP BY lager_id"  # 1 Zeile fehlt: halbe Punkte
VORLAGE = "funktion fak(n)\n  \nende"


def _start(ordner, wiso: bool = True):
    anlegen(ordner, wiso=wiso)
    con = db.verbinden(ordner / "saku.db")
    db.setze_einstellung(con, "einfuehrung", "gesehen")
    app = create_app(ordner)
    app.config["TESTING"] = True
    return con, app.test_client()


@pytest.fixture
def wiso(tmp_path):
    con, client = _start(tmp_path)
    yield con, client
    con.close()


def _id(con, text: str) -> int:
    return con.execute("SELECT id FROM teilaufgabe WHERE text LIKE ?", (f"%{text}%",)).fetchone()[0]


def _heft(con) -> dict[str, int]:
    """Eine laufende Simulation mit festem Inhalt und jeder Art von Eingabe: anklickbar (Auswahl, Reihenfolge, Zuordnung),
    SQL mit Sandbox, Code mit Vorlage, Freitext. Gibt die Teilaufgaben nach Namen zurück, sim ist die Simulation."""
    t = {name: _id(con, text) for name, text in (
        ("wahl", "Laufzeitklasse"), ("code", "Fakultät"), ("lager", "Anzahl Artikel je Lager"), ("frei", "3. Normalform"),
        ("join", "per JOIN"), ("zuordnung", "ER-Modell"), ("reihenfolge", "binär"))}
    formate = {"wahl": _wahl("einfach", ["O(n)", "O(n²)", "O(log n)"], ["2"]),
               "code": {"art": "code", "optionen": [], "ziele": [], "richtig": [], "einheit": "", "vorlage": VORLAGE},
               "zuordnung": _wahl("zuordnung", ["Kunde", "Fahrrad"], ["1=1", "2=2"], ziele=["Entität A", "Entität B"]),
               "reihenfolge": _wahl("reihenfolge", ["Hälfte verwerfen", "Mitte vergleichen"], ["2", "1"])}
    for name, antwort in formate.items():
        con.execute("UPDATE teilaufgabe SET antwort = ? WHERE id = ?", (json.dumps(antwort), t[name]))
    sim_id = con.execute("INSERT INTO simulation (bereich, dauer_min) VALUES (?, 90)", (ALGORITHMEN,)).lastrowid
    con.executemany("INSERT INTO simulation_teilaufgabe (simulation_id, teilaufgabe_id, position) VALUES (?, ?, ?)",
                    [(sim_id, t_id, pos) for pos, t_id in enumerate(t.values())])
    con.commit()
    return t | {"sim": sim_id}


def _eingaben(t: dict) -> dict[int, dict]:
    """Zu jeder Teilaufgabe aus _heft, was eingegeben wird, in der Gestalt des AntwortWert der App."""
    leer = {"wahl": [], "zahl": "", "position": [], "ziel": [], "text": ""}
    return {t["wahl"]: leer | {"wahl": ["2"]}, t["code"]: leer | {"text": VORLAGE}, t["lager"]: leer | {"text": TEILWEISE},
            t["frei"]: leer | {"text": "Lager und Artikel trennen\n  mit Fremdschlüssel"}, t["join"]: leer | {"text": "SELEC"},
            t["zuordnung"]: leer | {"ziel": [{"wert": "1", "ziel": "1"}]},
            t["reihenfolge"]: leer | {"position": [{"wert": "1", "platz": "2"}, {"wert": "2", "platz": "1"}]}}


def _rumpf(eingaben: dict[int, dict]) -> dict:
    return {"antworten": [{"teilaufgabe_id": t_id, "eingabe": e} for t_id, e in eingaben.items()]}


def _formular(con, eingaben: dict[int, dict]) -> dict:
    """Dieselben Eingaben, wie das Heft der Web-Oberfläche sie abschickt."""
    felder = {}
    for t_id, e in eingaben.items():
        format_ = json.loads(con.execute("SELECT antwort FROM teilaufgabe WHERE id = ?", (t_id,)).fetchone()[0] or "null")
        if format_ and format_["richtig"]:
            felder |= {f"antwort-{t_id}-art": format_["art"], f"antwort-{t_id}-wahl": e["wahl"], f"antwort-{t_id}-zahl": e["zahl"]}
            felder |= {f"antwort-{t_id}-position-{p['wert']}": p["platz"] for p in e["position"]}
            felder |= {f"antwort-{t_id}-ziel-{z['wert']}": z["ziel"] for z in e["ziel"]}
        else:  # das Heft im Web zeigt die Vorlage nicht im Feld: unverändert heißt dort leer
            felder[f"antwort-{t_id}"] = "" if e["text"] == VORLAGE else e["text"]
    return felder


def _zeilen(con) -> dict:
    """Was Abgabe und Auswertung in die Datenbank schreiben, ohne Zeitpunkte."""
    abfragen = {
        "simulation": "SELECT bereich, dauer_min, beendet_am IS NOT NULL, punkte_erreicht, punkte_moeglich, note, bestanden FROM simulation ORDER BY id",
        "antworten": "SELECT teilaufgabe_id, position, antwort, punkte_erreicht, quelle FROM simulation_teilaufgabe ORDER BY simulation_id, position",
        "bewertungen": "SELECT teilaufgabe_id, ergebnis, quelle, dauer_s, antwort, punkte FROM bewertung ORDER BY teilaufgabe_id, id",
        "karten": "SELECT teilaufgabe_id, status, serie, markiert FROM karte ORDER BY teilaufgabe_id",
    }
    return {name: [tuple(z) for z in con.execute(sql)] for name, sql in abfragen.items()}


def test_uebersicht(client, con):
    daten = client.get("/api/shiken").get_json()
    seite = client.get("/shiken/").get_data(as_text=True)
    assert [b["bereich"] for b in daten["bereiche"]] == [ALGORITHMEN, "Planen eines Softwareproduktes"]  # Demo ohne WiSo: kein Schnelltest
    assert daten["bereiche"][1] == {"bereich": "Planen eines Softwareproduktes", "name": "Planen eines Softwareproduktes", "hinweis": None,
                                    "etikett": "Prüfungsbereich", "eckdaten": "90 Minuten · 2 Aufgaben · aus 1 Prüfung"}
    # dieselben Sätze wie auf der Seite
    assert all(b["eckdaten"] in seite for b in daten["bereiche"]) and daten["motto"] in seite and daten["erklaerung"] in seite
    assert daten["motto"].startswith("Viel Erfolg.") and daten["leer"] is None and daten["laufend"] is None
    assert daten["verlauf"] == [] and daten["verlauf_leer"].endswith("vollen Blüte, 満開.")
    h = daten["hochrechnung"]
    assert (h["punkte"], h["note"], h["bestanden"], h["urteil"], h["ergaenzungen"]) == (None, None, None, "noch offen", [])
    assert [z["einstellung"] for z in h["zeilen"]] == ["note_ap1", "note_projekt", "note_pb2", "note_pb3", "note_wiso"]
    assert h["zeilen"][1] == {"einstellung": "note_projekt", "name": "Betriebliche Projektarbeit mit Präsentation und Fachgespräch",
                              "gewicht": "50 %", "punkte": None, "eigene_punkte": None, "quelle": "fehlt noch", "note": None}
    assert len(h["regeln"]) == 5 and all(r["erfuellt"] is None for r in h["regeln"]) and h["erklaerung"] in seite

    con.execute("DELETE FROM pruefung")
    con.commit()
    leer = client.get("/api/shiken").get_json()
    assert leer["bereiche"] == [] and leer["leer"] == "Noch ist der Garten leer. Lege deine Prüfungen in data/pdfs und starte die Analyse."


def test_uebersicht_mit_schnelltest_verlauf_und_hochrechnung(wiso):
    con, client = wiso
    for bestanden in (True, False):  # zwei ausgewertete Simulationen, danach läuft eine dritte
        sim_id = client.post("/api/shiken/neu", json={"bereich": ALGORITHMEN}).get_json()["id"]
        teile = client.post(f"/api/shiken/{sim_id}/abgeben").get_json()["auswertung"]["teilaufgaben"]
        punkte = [{"teilaufgabe_id": t["teilaufgabe"]["id"], "punkte": t["teilaufgabe"]["punkte"] if bestanden else 1} for t in teile]
        assert client.post(f"/api/shiken/{sim_id}/auswertung", json={"punkte": punkte}).get_json()["auswertung"]["fertig"]
    laufend = client.post("/api/shiken/neu", json={"bereich": "Planen eines Softwareproduktes"}).get_json()["id"]
    # eigene Punkte über die Einstellungen, wie die Felder der Hochrechnung im Web
    for schluessel, wert in (("ap1", "60"), ("projekt", "90"), ("pb2", "40"), ("wiso", "72,5")):
        assert client.post(f"/api/einstellungen/note_{schluessel}", json={"wert": wert}).status_code == 200

    daten = beispiel(client.get("/api/shiken"), "shiken-uebersicht")
    seite = " ".join(client.get("/shiken/").get_data(as_text=True).split())
    assert daten["bereiche"][-1] == {
        "bereich": simulation.SCHNELLTEST, "etikett": "Schnelltest", "name": "WiSo gemischt",
        "eckdaten": "12 Teilaufgaben zum Anklicken · etwa 25 Minuten · aus 2 Terminen",
        "hinweis": "Zufällig quer durch alle Termine, Zeit wie in der Prüfung. Saku wertet sofort aus."}
    assert daten["bereiche"][-1]["eckdaten"] in seite and daten["bereiche"][-1]["hinweis"] in seite
    assert daten["laufend"] == {"id": laufend, "hinweis": "Eine Simulation läuft noch: Planen eines Softwareproduktes.",
                                "gesperrt": "Es läuft schon eine Simulation"}
    assert daten["laufend"]["hinweis"] in seite and daten["laufend"]["gesperrt"] in seite
    laeuft, nicht, bestanden = daten["verlauf"]  # neueste zuerst
    assert (laeuft["id"], laeuft["stand"], laeuft["ergebnis"], laeuft["punkte"], laeuft["note"], laeuft["bestanden"]) == (
        laufend, "laeuft", "Läuft", None, None, None)
    assert (bestanden["stand"], bestanden["punkte"], bestanden["note"], bestanden["bestanden"], bestanden["ergebnis"]) == (
        "fertig", 100, "1 · sehr gut", True, "Bestanden")
    assert (nicht["stand"], nicht["note"], nicht["bestanden"], nicht["ergebnis"]) == ("fertig", "6 · ungenügend", False, "Noch nicht")
    assert bestanden["datum"] in seite and bestanden["gestartet_am"].endswith("Z") and "1 · sehr gut" in seite
    h = daten["hochrechnung"]
    zeilen = {z["einstellung"]: z for z in h["zeilen"]}
    assert (zeilen["note_wiso"]["eigene_punkte"], zeilen["note_wiso"]["punkte"], zeilen["note_wiso"]["quelle"]) == (72, 72, "deine Angabe")
    assert (zeilen["note_pb3"]["eigene_punkte"], zeilen["note_pb3"]["quelle"], zeilen["note_pb3"]["note"]) == (None, "letzte Simulation", 6)
    assert (h["punkte"], h["bestanden"], h["urteil"]) == (round(0.2 * 60 + 0.5 * 90 + 4 + zeilen["note_pb3"]["punkte"] / 10 + 7.25), False, "nicht bestanden")
    assert h["note"] == "Punkte · Note 3" and f">{h['punkte']}</span>" in seite and h["note"] in seite
    assert h["ergaenzungen"] == ["Mündliche Ergänzungsprüfung in Planen eines Softwareproduktes möglich: mit 70 Punkten im Mündlichen "
                                 "wäre der Bereich ausreichend (schriftlich zählt doppelt)."] and h["ergaenzungen"][0] in seite
    assert {r["text"]: r["erfuellt"] for r in h["regeln"]}["Kein Bereich von Teil 2 ungenügend"] is False

    offen = client.post(f"/api/shiken/{laufend}/abgeben").get_json()
    assert offen["auswertung"]["fertig"] is False
    assert client.get("/api/shiken").get_json()["verlauf"][0]["ergebnis"] == "Auswertung offen"


def test_neu_stellt_zusammen_wie_im_web(client, con):
    daten = client.post("/api/shiken/neu", json={"bereich": ALGORITHMEN}).get_json()
    sim = con.execute("SELECT * FROM simulation").fetchone()
    heft = daten["simulation"]
    assert (daten["id"], daten["bereich"], daten["auswertung"]) == (sim["id"], ALGORITHMEN, None)
    assert (heft["dauer_min"], len(heft["aufgaben"])) == simulation.aufbau(con, ALGORITHMEN) and 5390 <= heft["rest"] <= 5400
    ids = [t["teilaufgabe"]["id"] for a in heft["aufgaben"] for t in a["teilaufgaben"]]
    assert ids == [z[0] for z in con.execute("SELECT teilaufgabe_id FROM simulation_teilaufgabe ORDER BY position")]
    # läuft schon eine, kommt sie zurück, egal über welchen Weg
    assert client.post("/api/shiken/neu", json={"bereich": "Planen eines Softwareproduktes"}).get_json()["id"] == sim["id"]
    assert client.post("/shiken/neu", data={"bereich": ALGORITHMEN}).headers["Location"].endswith(f"/shiken/{sim['id']}")
    assert con.execute("SELECT COUNT(*) FROM simulation").fetchone()[0] == 1
    client.post(f"/api/shiken/{sim['id']}/abgeben")
    for rumpf in ({}, {"bereich": "gibt es nicht"}, {"bereich": simulation.SCHNELLTEST}, {"bereich": ["x"]}, [1]):  # Demo ohne WiSo
        antwort = client.post("/api/shiken/neu", json=rumpf)
        assert antwort.status_code == 400 and antwort.get_json() == {"fehler": "In diesem Prüfungsbereich gibt es keine Aufgaben."}, rumpf
    assert client.post("/api/shiken/neu", data="kein json").status_code == 400
    assert con.execute("SELECT COUNT(*) FROM simulation").fetchone()[0] == 1
    for pfad in ("/api/shiken/999", "/api/shiken/999/auswertung"):
        assert client.get(pfad).get_json() == {"fehler": "Das gibt es nicht."}
    for pfad in ("speichern", "abgeben", "auswertung"):
        assert client.post(f"/api/shiken/999/{pfad}").status_code == 404


def test_heft_mit_gespeicherten_antworten(client, con):
    t = _heft(con)
    pfad = f"/api/shiken/{t['sim']}"
    heft = client.get(pfad).get_json()["simulation"]
    seite = client.get(f"/shiken/{t['sim']}").get_data(as_text=True)
    assert heft["daten"] == "3 Aufgaben · 90 Minuten Prüfungszeit · 48 Punkte" and heft["daten"] in seite
    assert len(heft["hinweise"]) == 3 and all(h in seite for h in heft["hinweise"]) and "Plane etwa 1,9 Minuten je Punkt." in heft["hinweise"][0]
    assert [(a["titel"], a["zeit"], a["herkunft"]) for a in heft["aufgaben"]] == [
        ("1. Aufgabe (10 Punkte)", "≈ 19 min", "aus Winter 2023/24, Aufgabe 1"), ("2. Aufgabe (18 Punkte)", "≈ 34 min", "aus Winter 2023/24, Aufgabe 2"),
        ("3. Aufgabe (20 Punkte)", "≈ 38 min", "aus Sommer 2024, Aufgabe 1")]
    assert all(a["titel"] in seite and a["zeit"] in seite and a["herkunft"] in seite for a in heft["aufgaben"])
    assert all("Einleitung zu Aufgabe" in a["kontext_html"] for a in heft["aufgaben"])  # einmal je Aufgabe, nicht je Teilaufgabe
    assert all(x["teilaufgabe"]["kontext_html"] is None for a in heft["aufgaben"] for x in a["teilaufgaben"])
    teile = {x["teilaufgabe"]["id"]: x for a in heft["aufgaben"] for x in a["teilaufgaben"]}
    assert {name: teile[t[name]]["teilaufgabe"]["antwort"]["art"] for name in t if name != "sim"} == {
        "wahl": "einfach", "code": "code", "lager": "sql", "frei": "frei", "join": "sql", "zuordnung": "zuordnung", "reihenfolge": "reihenfolge"}
    assert teile[t["wahl"]]["kennung"] == "b)" and teile[t["wahl"]]["teilaufgabe"]["punkte_text"] == "4 Punkte"
    leer = {"wahl": [], "zahl": "", "position": [], "ziel": [], "text": ""}
    assert teile[t["wahl"]]["eingabe"] == leer and teile[t["code"]]["eingabe"] == leer | {"text": VORLAGE}  # Code beginnt mit der Vorlage
    assert "richtig" not in json.dumps(heft) and "loesung" not in json.dumps(heft)  # keine Lösung im Heft

    eingaben = _eingaben(t)
    gespeichert = beispiel(client.post(f"{pfad}/speichern", json=_rumpf(eingaben)), "shiken-gespeichert")
    assert gespeichert["meldung"].startswith("Gespeichert um ") and 5390 <= gespeichert["rest"] <= 5400
    antworten = dict(con.execute("SELECT teilaufgabe_id, antwort FROM simulation_teilaufgabe"))
    assert json.loads(antworten[t["wahl"]]) == {"wahl": ["2"], "zahl": "", "position": {}, "ziel": {}}  # anklickbar: JSON wie antwort.eingabe
    assert json.loads(antworten[t["reihenfolge"]])["position"] == {"1": "2", "2": "1"}
    assert antworten[t["lager"]] == TEILWEISE and antworten[t["frei"]].endswith("\n  mit Fremdschlüssel")  # Einrückung bleibt
    assert antworten[t["code"]] is None  # nur die Vorlage: keine Antwort

    # wieder geöffnet (Reiter gewechselt, App neu gestartet): alles steht wieder da, in der Gestalt, in der die App es schickt
    wieder = beispiel(client.get(pfad), "shiken-simulation")["simulation"]
    assert {x["teilaufgabe"]["id"]: x["eingabe"] for a in wieder["aufgaben"] for x in a["teilaufgaben"]} == eingaben
    assert "Mitte vergleichen" in client.get(f"/shiken/{t['sim']}").get_data(as_text=True)  # und im Web dieselbe Antwort
    # unbekannte Teilaufgaben und kaputte Einträge ändern nichts
    for kaputt in ([{"teilaufgabe_id": 1, "eingabe": {"text": "fremd"}}], [{"teilaufgabe_id": True}, 5, {"teilaufgabe_id": [1]}], "x",
                   [{"teilaufgabe_id": t["wahl"]}], [{"teilaufgabe_id": t["frei"], "eingabe": {"text": 10 ** 400, "wahl": {"a": 1}}}]):
        assert client.post(f"{pfad}/speichern", json={"antworten": kaputt}).status_code == 200, kaputt
    nachher = dict(con.execute("SELECT teilaufgabe_id, antwort FROM simulation_teilaufgabe"))
    assert json.loads(nachher[t["wahl"]])["wahl"] == [] and nachher[t["lager"]] == TEILWEISE  # ohne Eingabe: leere Auswahl
    assert client.post(f"{pfad}/speichern", data="kein json").status_code == 200


def test_auswertung_mit_vorschlag_und_nur_einmal(client, con):
    t = _heft(con)
    pfad = f"/api/shiken/{t['sim']}"
    daten = beispiel(client.post(f"{pfad}/abgeben", json=_rumpf(_eingaben(t))), "shiken-auswertung-offen")
    a = daten["auswertung"]
    seite = " ".join(client.get(f"/shiken/{t['sim']}/auswertung").get_data(as_text=True).split())
    assert daten["simulation"] is None and (a["fertig"], a["ergebnis"]) == (False, None)
    assert a["erklaerung"].startswith("Abgegeben. Vergleiche jede Antwort") and a["erklaerung"].endswith("du kannst die Punkte noch ändern.")
    assert "Sensei" not in a["erklaerung"] and a["erklaerung"].split(". ")[-1] in seite
    teile = {x["teilaufgabe"]["id"]: x for x in a["teilaufgaben"]}
    assert [x["teilaufgabe"]["id"] for x in a["teilaufgaben"]] == [t_id for name, t_id in t.items() if name != "sim"]
    # anklickbar: vorbelegt und mit Marken; SQL: vorbelegt mit Hinweis oder der Meldung; frei: nur der Stichpunkt-Abgleich
    wahl, lager, join, frei, code = (teile[t[name]] for name in ("wahl", "lager", "join", "frei", "code"))
    assert (wahl["vorbelegt"], wahl["auto"], wahl["von"], wahl["eigene"]) == ("4", {"text": "automatisch bewertet", "fehler": False}, "von 4", None)
    assert wahl["marken"] == [{"wert": "1", "richtig": None, "hinweis": None}, {"wert": "2", "richtig": True, "hinweis": None},
                              {"wert": "3", "richtig": None, "hinweis": None}] and wahl["eingabe"]["wahl"] == ["2"]
    assert (teile[t["zuordnung"]]["vorbelegt"], teile[t["reihenfolge"]]["vorbelegt"]) == ("4", "6")  # halb zugeordnet, Reihenfolge stimmt
    assert [m["hinweis"] for m in teile[t["reihenfolge"]]["marken"]] == ["Platz 2", "Platz 1"]
    assert (lager["vorbelegt"], lager["auto"], lager["marken"], lager["eigene"]) == (
        "4", {"text": "automatisch bewertet: 1 Zeile fehlt.", "fehler": False}, None, TEILWEISE)
    assert join["vorbelegt"] == "0" and join["auto"]["fehler"] and join["auto"]["text"].startswith("0 Punkte vorbelegt: SQLite meldet")
    assert lager["auto"]["text"] in seite and "0 Punkte vorbelegt: SQLite meldet" in seite
    assert (frei["vorbelegt"], frei["auto"], frei["von"]) == (None, None, "von 10") and "Stichpunkte: 1 von 1 erkannt" in frei["stichpunkte_html"]
    assert (code["eigene"], code["stichpunkte_html"], code["vorbelegt"]) == (None, None, None)
    assert all(x["loesung_html"].startswith("<!doctype html>") and x["erreicht"] is None and x["bewertet"] is None for x in a["teilaufgaben"])
    assert client.get(pfad).get_json() == daten == client.get(f"{pfad}/auswertung").get_json()  # beide Adressen, derselbe Stand

    for kaputt in ("x", "nan", "1e999", None, True, [4], float("inf")):  # keine Zahl: ein Satz, nichts ausgewertet
        antwort = client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": t["wahl"], "punkte": kaputt}]})
        assert antwort.status_code == 400 and antwort.get_json()["fehler"].startswith("Punkte sind Zahlen"), kaputt
    assert client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": "1", "punkte": 1}]}).status_code == 400
    assert con.execute("SELECT note FROM simulation").fetchone()[0] is None and con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 0

    punkte = {t["wahl"]: "4", t["lager"]: 4, t["frei"]: "7,5", t["join"]: 99, t["zuordnung"]: -3}  # Zahl oder Text; begrenzt wird wie im Web
    fertig = beispiel(client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": k, "punkte": v} for k, v in punkte.items()]}),
                      "shiken-auswertung")["auswertung"]
    sim = con.execute("SELECT * FROM simulation").fetchone()
    assert (sim["punkte_erreicht"], sim["punkte_moeglich"], sim["note"], sim["bestanden"]) == (21.5, 48, 5, 0)
    seite = " ".join(client.get(f"/shiken/{t['sim']}/auswertung").get_data(as_text=True).split())
    e = fertig["ergebnis"]
    assert fertig["fertig"] and fertig["erklaerung"] is None and e["bestanden"] is False and e["fehlerkorb"] == "/keiko/?modus=fehler"
    assert e["satz"].startswith("Noch nicht. Die meisten Punkte kosteten: ") and e["satz"] in seite
    assert e["punkte"] == "21,5 von 48 Punkten · umgerechnet 45 von 100 · Note 5 · mangelhaft" and e["punkte"] in seite and e["hinweis"] in seite
    nach = {x["teilaufgabe"]["id"]: x for x in fertig["teilaufgaben"]}
    assert (nach[t["frei"]]["erreicht"], nach[t["frei"]]["bewertet"], nach[t["frei"]]["stichpunkte_html"]) == ("7,5 von 10", None, None)
    assert (nach[t["lager"]]["erreicht"], nach[t["lager"]]["bewertet"], nach[t["lager"]]["vorbelegt"]) == ("4 von 8", "automatisch bewertet", None)
    assert (nach[t["join"]]["erreicht"], nach[t["join"]]["bewertet"]) == ("6 von 6", "selbst bewertet, automatisch wären es 0")
    assert nach[t["zuordnung"]]["erreicht"] == "0 von 8" and nach[t["code"]]["erreicht"] == "0 von 6" and nach[t["wahl"]]["marken"]
    assert con.execute("SELECT COUNT(*) FROM bewertung WHERE quelle = 'simulation'").fetchone()[0] == 7

    # nur einmal: weder eine zweite Auswertung noch spätes Speichern oder Abgeben ändern etwas
    vorher = _zeilen(con)
    zweite = client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": k, "punkte": 0} for k in punkte]})
    assert zweite.status_code == 200 and zweite.get_json()["auswertung"]["ergebnis"] == e
    assert client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": 1, "punkte": "x"}]}).status_code == 200
    client.post(f"{pfad}/speichern", json=_rumpf({t["frei"]: {"text": "zu spät"}}))
    client.post(f"{pfad}/abgeben", json=_rumpf({t["frei"]: {"text": "zu spät"}}))
    assert _zeilen(con) == vorher


def test_laeuft_noch_oder_zeit_um(client, con):
    t = _heft(con)
    pfad = f"/api/shiken/{t['sim']}"
    # auswerten, solange sie läuft: nichts passiert, zurück kommt das Heft (im Web die Weiterleitung dorthin)
    frueh = client.post(f"{pfad}/auswertung", json={"punkte": [{"teilaufgabe_id": t["frei"], "punkte": 5}]}).get_json()
    assert frueh["simulation"] and frueh["auswertung"] is None and con.execute("SELECT beendet_am FROM simulation").fetchone()[0] is None
    con.execute("UPDATE simulation SET gestartet_am = datetime('now', '-89 minutes', '-30 seconds')")
    con.commit()
    assert 25 <= client.get(pfad).get_json()["simulation"]["rest"] <= 30  # die Uhr des Servers
    con.execute("UPDATE simulation SET gestartet_am = datetime('now', '-91 minutes')")
    con.commit()
    # Zeit um: gespeichert wird noch (rest 0 sagt der App: abgeben), die Abgabe nimmt die letzten Antworten mit
    assert client.post(f"{pfad}/speichern", json=_rumpf({t["frei"]: {"text": "kurz vor knapp"}})).get_json()["rest"] == 0
    assert client.get(pfad).get_json()["simulation"] is None
    daten = client.post(f"{pfad}/abgeben", json=_rumpf({t["lager"]: {"text": TEILWEISE}})).get_json()
    eigene = {x["teilaufgabe"]["id"]: x["eigene"] for x in daten["auswertung"]["teilaufgaben"]}
    assert (eigene[t["frei"]], eigene[t["lager"]]) == ("kurz vor knapp", TEILWEISE) and daten["auswertung"]["fertig"] is False
    ende = con.execute("SELECT beendet_am = datetime(gestartet_am, '+90 minutes') FROM simulation").fetchone()[0]
    assert ende == 1  # beendet zum Ende der Prüfungszeit, nicht erst bei der Abgabe


def test_anklickbar_ohne_loesung_bleibt_text(client, con):
    """Wie im Heft der Web-Oberfläche: Auswahl ohne hinterlegte Lösung prüft Saku nicht, die Optionen stehen in der Aufgabe."""
    t = _heft(con)
    con.execute("UPDATE teilaufgabe SET inhalt = 'Bestimmen Sie die **Laufzeitklasse**.', antwort = ? WHERE id = ?",
                (json.dumps(_wahl("einfach", ["O(n)", "O(n²)"], [])), t["wahl"]))
    con.commit()
    pfad = f"/api/shiken/{t['sim']}"
    client.post(f"{pfad}/speichern", json=_rumpf({t["wahl"]: {"wahl": ["2"], "text": "O(n²), zwei Schleifen"}}))
    teil = next(x for a in client.get(pfad).get_json()["simulation"]["aufgaben"] for x in a["teilaufgaben"] if x["teilaufgabe"]["id"] == t["wahl"])
    assert teil["teilaufgabe"]["antwort"]["art"] == "frei" and teil["teilaufgabe"]["antwort"]["optionen"] == []
    assert "aufgabe-optionen" in teil["teilaufgabe"]["aufgabe_html"] and teil["eingabe"]["text"] == "O(n²), zwei Schleifen"
    assert con.execute("SELECT antwort FROM simulation_teilaufgabe WHERE teilaufgabe_id = ?", (t["wahl"],)).fetchone()[0] == "O(n²), zwei Schleifen"


def test_schnelltest_ist_gleich_ausgewertet(wiso):
    con, client = wiso
    daten = client.post("/api/shiken/neu", json={"bereich": simulation.SCHNELLTEST}).get_json()
    pfad, heft = f"/api/shiken/{daten['id']}", daten["simulation"]
    assert daten["bereich"] == simulation.SCHNELLTEST and "Alles hier prüft Saku bei der Abgabe selbst" in heft["hinweise"][2]
    teile = [x["teilaufgabe"] for a in heft["aufgaben"] for x in a["teilaufgaben"]]
    assert len(teile) == 12 and {x["antwort"]["art"] for x in teile} == {"einfach", "mehrfach", "zahl", "reihenfolge", "zuordnung"}
    formate = {z["id"]: json.loads(z["antwort"]) for z in con.execute("SELECT id, antwort FROM teilaufgabe WHERE antwort IS NOT NULL")}
    eingaben = {}
    for x in teile[:8]:  # die ersten acht richtig, der Rest bleibt leer
        a = formate[x["id"]]
        eingaben[x["id"]] = {"wahl": a["richtig"] if a["art"] in ("einfach", "mehrfach") else [], "zahl": a["richtig"][0] if a["art"] == "zahl" else "",
                            "position": [{"wert": w, "platz": str(i)} for i, w in enumerate(a["richtig"], start=1)] if a["art"] == "reihenfolge" else [],
                            "ziel": [dict(zip(("wert", "ziel"), r.split("="))) for r in a["richtig"]] if a["art"] == "zuordnung" else []}
    fertig = client.post(f"{pfad}/abgeben", json=_rumpf(eingaben)).get_json()["auswertung"]
    sim = con.execute("SELECT * FROM simulation").fetchone()
    erreicht, moeglich = sum(x["punkte"] for x in teile[:8]), sum(x["punkte"] for x in teile)
    assert (sim["punkte_erreicht"], sim["punkte_moeglich"]) == (erreicht, moeglich) and fertig["fertig"] and fertig["erklaerung"] is None
    assert fertig["ergebnis"]["bestanden"] == (simulation.umrechnen(erreicht, moeglich) >= 50) == bool(sim["bestanden"])
    assert simulation.NOTEN[sim["note"]] in fertig["ergebnis"]["punkte"]
    assert all(x["marken"] and x["eigene"] is None and x["bewertet"] == "automatisch bewertet" for x in fertig["teilaufgaben"])
    richtig = [x for x in fertig["teilaufgaben"] if x["teilaufgabe"]["id"] in eingaben]
    assert all(m["richtig"] is not False for x in richtig for m in x["marken"]) and all(x["erreicht"].split(" von ")[0] != "0" for x in richtig)
    bewertungen = dict(con.execute("SELECT teilaufgabe_id, ergebnis FROM bewertung WHERE quelle = 'simulation'"))
    assert bewertungen == {x["id"]: 3 if x["id"] in eingaben else 1 for x in teile}
    # ein zweites Abgeben wertet nicht noch einmal aus
    assert client.post(f"{pfad}/abgeben", json=_rumpf({})).get_json()["auswertung"]["ergebnis"] == fertig["ergebnis"]
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 12


@pytest.mark.parametrize("schnelltest", [False, True])
def test_dieselben_zeilen_wie_ueber_die_formulare(tmp_path, schnelltest):
    """Lernstand geht nie verloren: speichern, abgeben und auswerten schreiben über die Schnittstelle dieselben Zeilen wie über
    die Formulare der Web-Oberfläche (Simulation, Antworten, Bewertungen, Fahrschul-Status)."""
    staende = []
    for weg in ("web", "app"):
        con, client = _start(tmp_path / weg)
        if schnelltest:
            sim_id = simulation.schnelltest(con, random.Random(3))
            formate = [(z["teilaufgabe_id"], json.loads(z["antwort"])) for z in con.execute(
                "SELECT st.teilaufgabe_id, t.antwort FROM simulation_teilaufgabe st JOIN teilaufgabe t ON t.id = st.teilaufgabe_id ORDER BY st.position")]
            leer = {"wahl": [], "zahl": "", "position": [], "ziel": [], "text": ""}
            eingaben = {t_id: leer | ({"wahl": a["richtig"][:1]} if a["art"] in ("einfach", "mehrfach") else {"zahl": "28 Tage"} if a["art"] == "zahl"
                                      else {"position": [{"wert": a["richtig"][0], "platz": "1"}]} if a["art"] == "reihenfolge"
                                      else {"ziel": [{"wert": "1", "ziel": "2"}]}) for t_id, a in formate[::2]}
            punkte = {}
        else:
            t = _heft(con)
            sim_id, eingaben = t["sim"], _eingaben(t)
            punkte = {t["wahl"]: "4", t["lager"]: "4", t["frei"]: "7,5", t["join"]: "0", t["zuordnung"]: "2.5", t["reihenfolge"]: "6", t["code"]: ""}
        erste = dict(list(eingaben.items())[:2])  # erst ein Teil zwischengespeichert, bei der Abgabe alles
        if weg == "web":
            assert client.post("/shiken/neu", data={"bereich": ALGORITHMEN}).headers["Location"].endswith(f"/shiken/{sim_id}")
            client.post(f"/shiken/{sim_id}/speichern", data=_formular(con, erste))
            client.post(f"/shiken/{sim_id}/abgeben", data=_formular(con, eingaben))
            client.post(f"/shiken/{sim_id}/auswertung", data={f"punkte-{k}": v for k, v in punkte.items()})
        else:
            assert client.post("/api/shiken/neu", json={"bereich": ALGORITHMEN}).get_json()["id"] == sim_id
            assert client.post(f"/api/shiken/{sim_id}/speichern", json=_rumpf(erste)).status_code == 200
            assert client.post(f"/api/shiken/{sim_id}/abgeben", json=_rumpf(eingaben)).status_code == 200
            rumpf = {"punkte": [{"teilaufgabe_id": k, "punkte": v} for k, v in punkte.items()]}
            assert client.post(f"/api/shiken/{sim_id}/auswertung", json=rumpf).get_json()["auswertung"]["fertig"]
        staende.append(_zeilen(con))
        con.close()
    web, app = staende
    assert web == app
    assert web["simulation"][0][2] == 1 and web["simulation"][0][5] is not None and len(web["bewertungen"]) == len(web["antworten"]) >= 7
    assert any(z[2] and z[2].startswith("{") for z in web["antworten"]) and any(z[4] and z[4].startswith("Gewählt: ") for z in web["bewertungen"])
