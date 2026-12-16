"""Schnittstelle für die iOS-App, Probeprüfung im Rechentrainer (docs/API.md): Start, Heft mit Restzeit, Zwischenspeichern,
Abgabe mit Punkten und Note. Gespeichert wird wie über die Formulare der Web-Oberfläche. Nur erfundene Aufgaben."""

import json

from saku import db
from saku.lernen import probepruefung, rechnen
from tests.api_hilfe import beispiel

SPALTEN = "pfad, aufgaben, eingaben, dauer_min, punkte, note, beendet_am IS NOT NULL"


def _probe(con, aufgaben: list, minuten_her: int = 0) -> int:
    pp_id = con.execute("INSERT INTO probepruefung (pfad, aufgaben, dauer_min, gestartet_am) VALUES ('AP1', ?, 90, datetime('now', ?))",
                        (json.dumps(aufgaben), f"-{minuten_her} minutes")).lastrowid
    con.commit()
    return pp_id


def _zeile(con, pp_id: int) -> tuple:
    return tuple(con.execute(f"SELECT {SPALTEN} FROM probepruefung WHERE id = ?", (pp_id,)).fetchone())


def _uebungen(con) -> list[tuple]:
    return [tuple(z) for z in con.execute("SELECT art, seed, richtig, felder_richtig, felder_gesamt FROM rechenuebung ORDER BY id")]


def _muster(con, pp_id: int) -> list[dict]:
    """Je Aufgabe die richtigen Eingaben nach Feldname."""
    zeile = con.execute("SELECT * FROM probepruefung WHERE id = ?", (pp_id,)).fetchone()
    return [{f.name: f.loesung if f.typ in ("sql", "code") else f.anzeige for f in x["aufgabe"].felder} for x in probepruefung.aufgaben(zeile)]


def _rumpf(eingaben: list[dict]) -> dict:
    return {"eingaben": [[{"name": name, "wert": wert} for name, wert in e.items()] for e in eingaben]}


def _formular(eingaben: list[dict]) -> dict:
    return {f"a{i}-{name}": wert for i, e in enumerate(eingaben, start=1) for name, wert in e.items()}


def _seite(client, pfad: str) -> str:
    return " ".join(client.get(pfad).get_data(as_text=True).split())


def test_start_neu_und_die_laufende(client, con):
    start = client.get("/api/rechnen/probe").get_json()
    assert start == {"ueberschrift": "12 Aufgaben, 90 Minuten, 100 Punkte.", "umfang": "AP2 · Anwendungsentwicklung",
                     "knopf": "Probeprüfung starten", "laufend": None, "verlauf": []}
    seite = _seite(client, "/rechnen/probe")  # dieselben Sätze wie die Seite
    assert f'<p class="ueberschrift">{start["ueberschrift"]}</p>' in seite and f'({start["umfang"]})' in seite and start["knopf"] in seite
    assert client.get("/api/rechnen").get_json()["probe"] == {"anzahl": 12, "minuten": 90}

    heft = client.post("/api/rechnen/probe/neu").get_json()
    assert len(heft["aufgaben"]) == 12 and heft["ergebnis"] is None and heft["minuten"] == 90 and 5390 < heft["rest"] <= 5400
    assert _zeile(con, heft["id"])[0] == "AP2-1201" and set(a["aufgabe"]["art"] for a in heft["aufgaben"]) <= set(rechnen.im_umfang("AP2-1201"))
    assert sum(int(a["punkte_text"].split()[0]) for a in heft["aufgaben"]) == 100
    assert all(a["aufgabe"]["frage_html"] and "loesung" not in str(a) for a in heft["aufgaben"])
    assert client.post("/api/rechnen/probe/neu").get_json()["id"] == heft["id"]  # die laufende statt einer zweiten
    assert client.post("/rechnen/probe/neu").headers["Location"] == f"/rechnen/probe/{heft['id']}"  # auch für das Web
    start = client.get("/api/rechnen/probe").get_json()
    assert (start["laufend"], start["knopf"]) == (heft["id"], "Weiter zur Probeprüfung")
    assert start["verlauf"] == [{"id": heft["id"], "datum": start["verlauf"][0]["datum"], "umfang": "AP2 · Anwendungsentwicklung", "punkte_text": None,
                                 "note_text": None, "bestanden": None, "ergebnis": "Läuft"}]
    db.setze_einstellung(con, "teil", "AP1")  # eine neue richtet sich nach dem gewählten Prüfungsteil
    assert client.get("/api/rechnen/probe").get_json()["umfang"] == "AP1 · Einrichten eines IT-gestützten Arbeitsplatzes"


def test_heft_speichern_abgeben_wie_im_web(client, con):
    """Dieselben Schritte über JSON und über die Formulare der Web-Oberfläche: dieselben Zeilen in probepruefung und rechenuebung."""
    aufgaben = [["select", 5, 30], ["algorithmus", 5, 40], ["subnetz", 7, 20], ["risiko", 1, 10]]
    app, web = _probe(con, aufgaben), _probe(con, aufgaben)
    heft = beispiel(client.get(f"/api/rechnen/probe/{app}"), "rechnen-probe")
    assert (heft["umfang"], heft["daten"]) == ("AP1 · Einrichten eines IT-gestützten Arbeitsplatzes", "4 Aufgaben · 90 Minuten Prüfungszeit · 100 Punkte")
    assert heft["zeitplan"] == "Lies jede Aufgabe ganz, bevor du anfängst. Plane etwa 0,9 Minuten je Punkt."
    erste = heft["aufgaben"][0]
    assert (erste["titel"], erste["zeit"], erste["punkte_text"]) == ("1. Aufgabe (30 Punkte)", "≈ 27 min", "30 Punkte")
    assert erste["herkunft"] == f"Datenbanken › {rechnen.erzeugen('select', 5).titel}"
    assert erste["aufgabe"]["ausfuehren"] and "Beispieldaten" in erste["aufgabe"]["beispieldaten_html"]  # SQL und Pseudocode darf man ausführen
    assert heft["aufgaben"][1]["aufgabe"]["ausfuehren"] and not heft["aufgaben"][2]["aufgabe"]["ausfuehren"]
    lauf = client.post("/api/rechnen/select/ausfuehren", json={"seed": erste["aufgabe"]["seed"], "eingabe": rechnen.erzeugen("select", 5).felder[0].loesung})
    assert "sql-tabelle" in lauf.get_json()["ergebnis_html"] and _uebungen(con) == []  # ausprobieren zählt nicht
    seite = _seite(client, f"/rechnen/probe/{web}")  # das Heft im Web: dieselben Sätze
    for a in heft["aufgaben"]:
        assert f'>{a["titel"]}</h2> <span class="heft-zeit klein">{a["zeit"]}</span>' in seite
        assert f'<p class="klein gedaempft heft-herkunft">{a["herkunft"]}</p>' in seite and f'<span class="heft-punkte zahl">{a["punkte_text"]}</span>' in seite
    assert f'<h2 class="heft-bereich">{heft["umfang"]}</h2> <p class="heft-daten zahl">{heft["daten"]}</p>' in seite and f'<li>{heft["zeitplan"]}</li>' in seite

    richtig = _muster(con, app)
    halb = [richtig[0], {"code": "AUSGABE 1"}, {k: v for n, (k, v) in enumerate(richtig[2].items()) if n % 2}, richtig[3]]
    gespeichert = beispiel(client.post(f"/api/rechnen/probe/{app}/speichern", json=_rumpf(halb[:2])), "rechnen-probe-gespeichert")
    assert gespeichert["text"].startswith("Gespeichert um ")
    assert client.post(f"/rechnen/probe/{web}/speichern", data=_formular(halb[:2])).get_data(as_text=True) == gespeichert["text"]
    assert _zeile(con, app) == _zeile(con, web) and json.loads(_zeile(con, app)[2])["a2-code"] == "AUSGABE 1"
    wieder = client.get(f"/api/rechnen/probe/{app}").get_json()  # zurück in der App: die Eingaben stehen wieder da
    assert wieder["aufgaben"][1]["eingaben"] == [{"name": "code", "wert": "AUSGABE 1"}] and wieder["ergebnis"] is None
    assert _uebungen(con) == []

    fertig = beispiel(client.post(f"/api/rechnen/probe/{app}/abgeben", json=_rumpf(halb)), "rechnen-probe-ergebnis")
    n = len(_uebungen(con))
    client.post(f"/rechnen/probe/{web}/abgeben", data=_formular(halb))
    assert _zeile(con, app) == _zeile(con, web) and _zeile(con, app)[4:] == (30 + 10 + 10, 4, 1)
    assert n == 4 and _uebungen(con)[:4] == _uebungen(con)[4:] == [("select", 5, 1, 1, 1), ("algorithmus", 5, 0, 0, 1), ("subnetz", 7, 0, 2, 4),
                                                                   ("risiko", 1, 1, *_uebungen(con)[3][3:])]
    e = fertig["ergebnis"]
    assert (e["punkte_text"], e["note_text"], e["bestanden"]) == ("50 von 100 Punkten", "Note 4 · ausreichend", True)
    assert e["hinweis"].startswith("IHK-Notenschlüssel, bestanden ab 50 Punkten · 0:0") and e["hinweis"].endswith(" min von 90 gebraucht")
    assert [a["punkte_text"] for a in e["aufgaben"]] == ["30 von 30 Punkten", "0 von 40 Punkten", "10 von 20 Punkten", "10 von 10 Punkten"]
    assert [a["rechenweg_offen"] for a in e["aufgaben"]] == [False, True, True, False]
    assert all("rechnen-weg" in a["rechenweg_html"] for a in e["aufgaben"]) and "struktogramm" in e["aufgaben"][1]["rechenweg_html"]
    assert [f["richtig"] for f in e["aufgaben"][2]["felder"]] == [False, True, False, True]
    assert all(f["loesung"] for f in e["aufgaben"][2]["felder"] if not f["richtig"]) and e["aufgaben"][1]["felder"][0]["loesung"] is None
    assert not any(a["aufgabe"]["ausfuehren"] or a["aufgabe"]["beispieldaten_html"] for a in fertig["aufgaben"])  # nach der Abgabe nicht mehr
    assert fertig["aufgaben"][1]["eingaben"] == [{"name": "code", "wert": "AUSGABE 1"}]
    seite = _seite(client, f"/rechnen/probe/{web}")  # die Auswertung im Web: dieselben Sätze
    assert '<p class="sprint-punkte"><span class="zahl">50</span> von 100 Punkten</p>' in seite and f'<p class="ueberschrift">{e["note_text"]}</p>' in seite
    assert '<p class="klein gedaempft">IHK-Notenschlüssel, bestanden ab 50 Punkten · 0:0' in seite
    assert all(f'<span class="heft-punkte zahl">{a["punkte_text"]}</span>' in seite for a in fertig["aufgaben"])  # im Heft knapper: 10 / 20
    assert [a["punkte_text"] for a in fertig["aufgaben"]] == ["30 / 30", "0 / 40", "10 / 20", "10 / 10"]
    assert seite.count('<details class="kontext" open>') == 2 and seite.count('<details class="kontext" >') == 2

    # doppelt abgegeben zählt einmal, und danach ändert nichts mehr etwas
    nochmal = client.post(f"/api/rechnen/probe/{app}/abgeben", json=_rumpf(richtig)).get_json()
    assert nochmal["ergebnis"]["punkte_text"] == "50 von 100 Punkten" and len(_uebungen(con)) == 8 and _zeile(con, app) == _zeile(con, web)
    assert client.post(f"/api/rechnen/probe/{app}/speichern", json=_rumpf(richtig)).get_json() == {"text": "Schon abgegeben"}
    assert client.get(f"/api/rechnen/probe/{app}").get_json()["ergebnis"] == nochmal["ergebnis"]

    start = beispiel(client.get("/api/rechnen/probe"), "rechnen-probe-start")
    assert start["laufend"] is None and [(p["punkte_text"], p["note_text"], p["bestanden"], p["ergebnis"]) for p in start["verlauf"]] == [
        ("50", "4 · ausreichend", True, "Bestanden")] * 2
    verlauf = _seite(client, "/rechnen/probe")
    assert '<td>4 · ausreichend</td> <td class="shiken-gokaku"><span class="wort"><span lang="ja" aria-hidden="true">合格</span> Bestanden</span></td>' in verlauf


def test_alles_richtig_und_leer(client, con):
    db.setze_einstellung(con, "teil", "AP1")
    heft = client.post("/api/rechnen/probe/neu").get_json()
    fertig = client.post(f"/api/rechnen/probe/{heft['id']}/abgeben", json=_rumpf(_muster(con, heft["id"]))).get_json()["ergebnis"]
    assert (fertig["punkte_text"], fertig["note_text"], fertig["bestanden"]) == ("100 von 100 Punkten", "Note 1 · sehr gut", True)
    assert not any(a["rechenweg_offen"] for a in fertig["aufgaben"]) and all(f["richtig"] for a in fertig["aufgaben"] for f in a["felder"])
    assert len(_uebungen(con)) == 12 and all(z[2] for z in _uebungen(con))

    leer = client.post("/api/rechnen/probe/neu").get_json()  # die erste ist abgegeben: eine neue
    assert leer["id"] != heft["id"]
    for rumpf in ({}, {"eingaben": "x"}, {"eingaben": [5, [7], [{"name": ["a"], "wert": {"b": 1}}]]}, [1]):
        null = client.post(f"/api/rechnen/probe/{leer['id']}/abgeben", json=rumpf).get_json()["ergebnis"]
        assert (null["punkte_text"], null["note_text"], null["bestanden"]) == ("0 von 100 Punkten", "Note 6 · ungenügend", False)
    assert len(_uebungen(con)) == 24 and not any(z[2] for z in _uebungen(con)[12:])
    verlauf = client.get("/api/rechnen/probe").get_json()["verlauf"]
    assert [(p["punkte_text"], p["ergebnis"], p["bestanden"]) for p in verlauf] == [("0", "Noch nicht", False), ("100", "Bestanden", True)]
    assert all(p["umfang"] == "AP1 · Einrichten eines IT-gestützten Arbeitsplatzes" for p in verlauf)  # in Worten, nicht der Schlüssel


def test_zeit_um_und_routen_robust(client, con):
    abgelaufen = _probe(con, [["subnetz", 1, 100]], minuten_her=120)
    richtig = _muster(con, abgelaufen)
    assert client.post(f"/api/rechnen/probe/{abgelaufen}/speichern", json=_rumpf(richtig)).get_json()["text"].startswith("Gespeichert")
    heft = client.get(f"/api/rechnen/probe/{abgelaufen}").get_json()
    assert heft["rest"] == 0 and heft["ergebnis"] is None  # die App gibt gleich ab, wie die Seite
    start = client.get("/api/rechnen/probe").get_json()
    assert start["laufend"] is None and start["verlauf"][0]["ergebnis"] == "Nicht abgegeben, öffnen wertet die gespeicherten Antworten aus"
    assert start["verlauf"][0]["ergebnis"] in _seite(client, "/rechnen/probe")
    fertig = client.post(f"/api/rechnen/probe/{abgelaufen}/abgeben", json=_rumpf(richtig)).get_json()["ergebnis"]
    assert fertig["punkte_text"] == "100 von 100 Punkten" and fertig["hinweis"].endswith("· 90:00 min von 90 gebraucht")

    kaputt, leer = _probe(con, [["gibtsnicht", 1, 100]]), _probe(con, [])
    for pfad in ("999", "abc", "-1", str(kaputt), str(leer)):
        assert client.get(f"/api/rechnen/probe/{pfad}").status_code == 404, pfad
        for schritt in ("speichern", "abgeben"):
            antwort = client.post(f"/api/rechnen/probe/{pfad}/{schritt}", json={})
            assert antwort.status_code == 404 and antwort.get_json() == {"fehler": "Das gibt es nicht."}, (pfad, schritt)
    assert client.get("/api/rechnen/probe/" + "9" * 30).get_json() == {"fehler": "Die Zahl ist zu groß."}
    assert client.get("/api/rechnen/probe/neu").status_code == 405  # anlegen ändert: nur mit POST
