"""Schnittstelle für die iOS-App, Bereich Rechnen (docs/API.md): Aufgaben aus dem Seed, Prüfen und Speichern wie im Web,
Gemischt, Sprint, Formelsammlung. Nur erfundene Aufgaben."""

import random
import re
from dataclasses import replace

from markupsafe import escape

from saku.lernen import rechnen
from saku.web.routen import rechnen as web
from tests.api_hilfe import beispiel, gleiche_gestalt

HTMX = {"HX-Request": "true"}
UMFANG = rechnen.im_umfang("AP2-1201")  # Demo: AP2 Anwendungsentwicklung, Subnetting gehört nicht dazu
TYPEN = {"zahl", "text", "ip", "ipv6", "liste", "datum", "pfad", "binaer", "hex", "wochentage", "verhaeltnis", "sql", "code"}


def _paare(eingaben: dict) -> list[dict]:
    return [{"name": name, "wert": wert} for name, wert in eingaben.items()]


def _richtig(a: rechnen.Aufgabe) -> dict:
    return {f.name: f.anzeige for f in a.felder}


def _pruefen(client, art: str, seed: int, eingaben: dict | None = None, **mehr):
    return client.post(f"/api/rechnen/{art}/pruefen", json={"seed": seed, "eingaben": _paare(eingaben or {})} | mehr)


def _karte(client, art: str, seed: int, eingaben: dict | None = None, **mehr) -> str:
    """Dieselbe Eingabe über die Karte der Web-Oberfläche; Leerraum zusammengezogen, so steht jedes Stück HTML in einer Zeile."""
    antwort = client.post(f"/rechnen/{art}/pruefen", data={"seed": seed} | {f"feld-{k}": v for k, v in (eingaben or {}).items()} | mehr, headers=HTMX)
    return " ".join(antwort.get_data(as_text=True).split())


def _auswertung(karte: str) -> str:
    """Das Stück der Karte zwischen Urteil und Rechenweg: was bei SQL abweicht, bei Pseudocode die Testfälle."""
    return karte[karte.index("</p>", karte.index('id="rechnen-urteil"')) + 4:karte.index('<p class="etikett">Rechenweg</p>')].strip()


def _in_einer_zeile(dokument: str) -> str:
    return " ".join(dokument.split())


def _zeilen(con) -> list[tuple]:
    return [tuple(z) for z in con.execute("SELECT art, seed, richtig, felder_richtig, felder_gesamt FROM rechenuebung ORDER BY id")]


def test_uebersicht(client, con):
    daten = beispiel(client.get("/api/rechnen"), "rechnen-uebersicht")
    assert [g["name"] for g in daten["gruppen"]] == [g for g, _ in web.arten_je_gruppe()]
    arten = {a["art"]: a for g in daten["gruppen"] for a in g["arten"]}
    assert set(arten) == set(rechnen.ARTEN) and daten["faellig"] == len(web.faellige(con)) > 0
    assert arten["subnetz"] == {"art": "subnetz", "titel": rechnen.ARTEN["subnetz"].titel, "faellig": False, "letzte": [],
                                "beschreibung": rechnen.ARTEN["subnetz"].beschreibung, "stand": "Noch nicht gerechnet"}
    assert {a for a in arten if arten[a]["faellig"]} == set(UMFANG)  # noch nie gerechnet: alles im Umfang ist fällig
    assert daten["heute"] == {"gerechnet": 0, "richtig": 0, "ziel": 5} and daten["sprint"] == {"anzahl": 5, "minuten": 15, "punkte": 20}
    a = rechnen.erzeugen("subnetz", 7)
    assert _pruefen(client, "subnetz", 7, _richtig(a)).status_code == 200
    assert _pruefen(client, "subnetz", 8, aufgeben=True).status_code == 200
    daten = client.get("/api/rechnen").get_json()
    subnetz = next(a for g in daten["gruppen"] for a in g["arten"] if a["art"] == "subnetz")
    assert subnetz["letzte"] == [1, 0] and subnetz["stand"] == "1 von 2 zuletzt · 2 gerechnet"
    assert daten["heute"] == {"gerechnet": 2, "richtig": 1, "ziel": 5}
    seite = client.get("/rechnen/").get_data(as_text=True)  # dieselben Sätze wie im Web
    assert '<span class="gedaempft zahl">1 von 2 zuletzt · 2 gerechnet</span>' in seite and '<span class="gedaempft">Noch nicht gerechnet</span>' in seite


def test_jede_art_als_aufgabe_und_richtig_geprueft(client, con):
    """Jede Art kommt als Aufgabe mit nativen Feldern und ohne Lösung; die richtigen Eingaben gelten als richtig."""
    muster = client.get("/api/rechnen/subnetz?seed=11").get_json()
    for art, kopf in rechnen.ARTEN.items():
        a = rechnen.erzeugen(art, 11)
        antwort = client.get(f"/api/rechnen/{art}?seed=11")
        assert antwort.status_code == 200, art
        daten = antwort.get_json()
        assert gleiche_gestalt(muster, daten), art
        assert (daten["art"], daten["seed"], daten["titel"], daten["gruppe"]) == (art, 11, a.titel, kopf.gruppe)
        assert daten["frage_html"].startswith("<!doctype html>") and "rechnen-frage" in daten["frage_html"]
        assert [(f["name"], f["label"], f["einheit"]) for f in daten["felder"]] == [(f.name, f.label, f.einheit) for f in a.felder]
        assert {f["typ"] for f in daten["felder"]} <= TYPEN, art  # jeden Typ kennt die App (Tastatur, Eingabe)
        assert "loesung" not in str(daten["felder"]) and daten["ausfuehren"] == bool(a.sandbox or a.testfaelle)
        if a.tabelle:
            zellen = [z for zeile in daten["tabelle"]["zeilen"] for z in zeile]
            assert {z["feld"] for z in zellen if z["feld"]} == a.tabellen_felder and all((z["text"] is None) != (z["feld"] is None) for z in zellen)
            assert all(len(zeile) == len(daten["tabelle"]["kopf"]) for zeile in daten["tabelle"]["zeilen"])
        ergebnis = _pruefen(client, art, 11, _richtig(a), start=daten["start"]).get_json()
        assert (ergebnis["stufe"], ergebnis["urteil"]) == (3, "Richtig."), art
        assert all(f["richtig"] and f["loesung"] is None for f in ergebnis["felder"]) and ergebnis["rechenweg_html"], art
    assert _zeilen(con) == [(art, 11, 1, n, n) for art in rechnen.ARTEN for n in [len(rechnen.erzeugen(art, 11).felder)]]


def test_aufgabe_beispiele_und_seed(client):
    daten = beispiel(client.get("/api/rechnen/subnetz?seed=7"), "rechnen-aufgabe")
    assert daten["art_titel"] == rechnen.ARTEN["subnetz"].titel and daten["tabelle"] is None and daten["beispieldaten_html"] is None
    assert client.get("/api/rechnen/subnetz?seed=7").get_json()["frage_html"] == daten["frage_html"]  # derselbe Seed, dieselbe Aufgabe
    neu = client.get("/api/rechnen/subnetz").get_json()
    assert 0 <= neu["seed"] < web.SEEDS and client.get(f"/api/rechnen/subnetz?seed={neu['seed']}").get_json()["frage_html"] == neu["frage_html"]
    assert client.get("/api/rechnen/subnetz?seed=abc").status_code == 200  # kein Seed: ein neuer, wie im Web
    assert client.get("/api/rechnen/gibtsnicht").get_json() == {"fehler": "Das gibt es nicht."}
    tabelle = beispiel(client.get("/api/rechnen/vlsm?seed=3"), "rechnen-aufgabe-tabelle")["tabelle"]
    assert tabelle["kopf"][0] == "Abteilung" and tabelle["zeilen"][0][1] == {"text": None, "feld": "0_netz"}
    datum = next(f for art in rechnen.ARTEN for f in client.get(f"/api/rechnen/{art}?seed=1").get_json()["felder"] if f["typ"] == "datum")
    assert datum["platzhalter"] == "TT.MM.JJJJ"
    for art, platzhalter in (("select", "SELECT …"), ("algorithmus", "// dein Pseudocode"),  # dieselben Platzhalter wie im Web
                             (next(a for a in rechnen.ARTEN if any(f.typ == "datum" for f in rechnen.erzeugen(a, 1).felder)), "TT.MM.JJJJ")):
        assert any(f["platzhalter"] == platzhalter for f in client.get(f"/api/rechnen/{art}?seed=1").get_json()["felder"])
        assert f'placeholder="{platzhalter}"' in client.get(f"/rechnen/{art}?seed=1").get_data(as_text=True)


def test_pruefen_speichert_wie_im_web(client, con):
    a = rechnen.erzeugen("subnetz", 7)
    n, feld = len(a.felder), next(f for f in a.felder if f.typisch)
    falsch = _richtig(a) | {feld.name: replace(feld, loesung=feld.typisch[0][0]).anzeige}  # ein typischer Denkfehler
    daten = beispiel(_pruefen(client, "subnetz", 7, falsch, start=1), "rechnen-ergebnis")
    assert (daten["stufe"], daten["urteil"], daten["hinweis"]) == (2, f"{n - 1} von {n} richtig.", None)
    assert next(f for f in daten["felder"] if f["name"] == feld.name) == {
        "name": feld.name, "richtig": False, "loesung": feld.anzeige, "denkfehler": feld.typisch[0][1]}
    assert "rechnen-weg" in daten["rechenweg_html"] and "formel-text" in daten["formeln_html"] and daten["auswertung_html"] is None
    # dieselbe Eingabe über die Karte im Web: derselbe Satz, dieselbe Zeile in rechenuebung
    karte = _karte(client, "subnetz", 7, falsch)
    assert f'<p class="keiko-urteil keiko-urteil--2" id="rechnen-urteil" role="status"> {daten["urteil"]} </p>' in karte
    assert feld.typisch[0][1] in karte
    assert _zeilen(con) == [("subnetz", 7, 0, n - 1, n)] * 2

    aufgegeben = _pruefen(client, "subnetz", 7, aufgeben=True).get_json()
    assert (aufgegeben["stufe"], aufgegeben["urteil"]) == (0, "Hier ist der Rechenweg.") and "nicht gelöst" in aufgegeben["hinweis"]
    assert [f["loesung"] for f in aufgegeben["felder"]] == [f.anzeige for f in a.felder]
    assert ('<p class="keiko-urteil" id="rechnen-urteil" role="status"> Hier ist der Rechenweg. '
            f'<span class="klein gedaempft">{aufgegeben["hinweis"]}</span> </p>') in _karte(client, "subnetz", 7, aufgeben="1")
    assert _zeilen(con)[-1] == ("subnetz", 7, 0, 0, n) and len(_zeilen(con)) == 4
    # nichts eingetragen oder kaputte Anfrage: ein Satz, nichts gespeichert
    leer = _pruefen(client, "subnetz", 7, {feld.name: "  "})
    assert leer.status_code == 400 and leer.get_json()["fehler"] == "Noch nichts eingetragen. Rechne erst, oder hol dir den Rechenweg."
    # im Web derselbe Satz, vor dem Punkt steht dort noch der Hinweis auf die Tasten
    assert ('<p class="hinweis hinweis--fehler klein" role="status">Noch nichts eingetragen. Rechne erst, oder hol dir den Rechenweg'
            '<span class="nur-tastatur"> mit ') in _karte(client, "subnetz", 7)
    for rumpf in ({}, {"seed": "7"}, {"seed": -1}, {"seed": 10 ** 30}, {"seed": True}, [1]):
        assert client.post("/api/rechnen/subnetz/pruefen", json=rumpf).status_code == 400, rumpf
    assert client.post("/api/rechnen/subnetz/pruefen", data="kein json").status_code == 400
    assert _pruefen(client, "gibtsnicht", 7).status_code == 404
    for kaputt in ("x", [1], {"name": 1}, [{"name": ["a"], "wert": {"b": 1}}, 5], [{"name": feld.name, "wert": 10 ** 400}]):
        assert client.post("/api/rechnen/subnetz/pruefen", json={"seed": 7, "eingaben": kaputt, "start": 10 ** 30}).status_code in (200, 400)
    assert len(_zeilen(con)) == 5  # nur die letzte Eingabe (eine riesige Zahl im Feld) ist ein Versuch


def test_urteil_in_denselben_saetzen_wie_die_karte(client):
    """Stufe und Satz kommen für Karte und App aus routen/rechnen.urteil: jeder Fall steht so auch in der Karte."""
    def beide(art, seed, eingaben, stufe, satz):
        daten = _pruefen(client, art, seed, eingaben).get_json()
        assert (daten["stufe"], daten["urteil"], daten["hinweis"]) == (stufe, satz, None), art
        assert f'<p class="keiko-urteil keiko-urteil--{stufe}" id="rechnen-urteil" role="status"> {satz} </p>' in _karte(client, art, seed, eingaben)
    a = rechnen.erzeugen("subnetz", 7)
    beide("subnetz", 7, _richtig(a), 3, "Richtig.")
    beide("subnetz", 7, {a.felder[0].name: a.felder[0].anzeige}, 2, f"1 von {len(a.felder)} richtig.")
    beide("subnetz", 7, {a.felder[0].name: "x"}, 1, "Leider falsch.")
    # SQL knapp daneben: richtige Zeilen ohne das verlangte ORDER BY
    seed, sql = next((s, a) for s in range(500) if "ORDER BY" in (a := rechnen.erzeugen("select", s)).felder[0].loesung.upper())
    ohne = re.sub(r"\s*ORDER BY.*?(;|$)", r"\1", sql.felder[0].loesung, flags=re.I | re.S)
    beide("select", seed, {sql.felder[0].name: ohne}, 2, "Fast richtig.")
    # Pseudocode: ein Teil der Testfälle besteht
    code = rechnen.erzeugen("algorithmus", 1)
    fast = next(x for alt, neu in ((" - 1", " - 2"), ("> ", ">= "), ("< ", "<= "), ("+ 1", "+ 2")) if (x := code.felder[0].loesung.replace(alt, neu))
                and 0 < sum(f["ok"] for f in rechnen.code_vergleich(code, x).get("faelle", [])) < len(code.testfaelle[0]))
    bestanden = sum(f["ok"] for f in rechnen.code_vergleich(code, fast)["faelle"])
    beide("algorithmus", 1, {code.felder[0].name: fast}, 2, f"{bestanden} von {len(code.testfaelle[0])} Testfällen bestanden.")


def test_feldnamen_bleiben_wie_sie_sind(client):
    """Felder heißen auch A, B, C: deshalb kommen Eingaben als Liste von {name, wert}, nicht als Objekt mit Feldnamen."""
    a = rechnen.erzeugen("risiko", 1)
    assert "A" in a.loesung
    assert _pruefen(client, "risiko", 1, _richtig(a)).get_json()["stufe"] == 3


def test_in_pruefungen_fuehrt_nach_ueben(client, con):
    art, p = next(iter(web.in_pruefungen(con).items()))
    verweis = _pruefen(client, art, 1, aufgeben=True).get_json()["in_pruefungen"]
    wort = "Teilaufgabe" if p["anzahl"] == 1 else "Teilaufgaben"
    assert verweis["text"] == f"In deinen Prüfungen: {p['anzahl']} {wort} zu {rechnen.ARTEN[art].titel} · zuletzt {p['zuletzt']}"
    # derselbe Satz in der Karte und in der Übersicht des Webs, dort die Anzahl in Tabellenziffern
    zeile = (f'<p class="klein rechnen-link rechnen-pruefungen">In deinen Prüfungen: <span class="zahl">{p["anzahl"]}</span> {wort} zu '
             f'{escape(rechnen.ARTEN[art].titel)} · zuletzt {p["zuletzt"]} · <a href="{escape(verweis["ziel"])}">üben →</a></p>')
    assert zeile in _karte(client, art, 1, aufgeben="1") and zeile in client.get("/rechnen/").get_data(as_text=True)
    assert verweis["ziel"].startswith("/keiko/?thema=") and client.get(verweis["ziel"]).status_code == 200
    ohne = next(a for a in rechnen.ARTEN if a not in web.in_pruefungen(con))
    assert _pruefen(client, ohne, 1, aufgeben=True).get_json()["in_pruefungen"] is None


def test_sql_ausfuehren_und_vergleich(client, con):
    a = rechnen.erzeugen("select", 1)
    feld = a.felder[0].name
    daten = beispiel(client.get("/api/rechnen/select?seed=1"), "rechnen-aufgabe-sql")
    assert daten["ausfuehren"] and "Beispieldaten" in daten["beispieldaten_html"] and daten["felder"][0]["platzhalter"] == "SELECT …"

    def ausfuehren(eingabe):
        return client.post("/api/rechnen/select/ausfuehren", json={"seed": 1, "eingabe": eingabe})
    lauf = beispiel(ausfuehren("SELECT name FROM kunde"), "rechnen-ausfuehren")
    assert "sql-tabelle" in lauf["ergebnis_html"] and "sql-fehler" in ausfuehren("SELEC").get_json()["ergebnis_html"]
    assert ausfuehren(None).status_code == 200 and client.post("/api/rechnen/select/ausfuehren", json={}).status_code == 400
    assert client.post("/api/rechnen/subnetz/ausfuehren", json={"seed": 1, "eingabe": "x"}).status_code == 404  # nichts auszuführen

    kaputt = _pruefen(client, "select", 1, {feld: "SELEC"})  # läuft nicht: keine Bewertung, nichts gespeichert
    assert kaputt.status_code == 400 and kaputt.get_json()["fehler"].endswith(" Korrigier die Anweisung oder hol dir die Musterlösung.")
    meldung = escape(kaputt.get_json()["fehler"].removesuffix("."))  # im Web derselbe Satz, vor dem Punkt der Hinweis auf die Tasten
    assert f'<p class="hinweis hinweis--fehler klein sql-fehler" role="status">{meldung}<span class="nur-tastatur"> mit ' in _karte(client, "select", 1, {feld: "SELEC"})
    assert _zeilen(con) == []
    daneben = _pruefen(client, "select", 1, {feld: "SELECT name FROM kunde"}).get_json()
    assert (daneben["stufe"], daneben["urteil"]) == (1, "Leider falsch.") and daneben["felder"][0]["loesung"] is None
    assert "sql-hinweise" in daneben["auswertung_html"] and "sql-tabelle" in daneben["auswertung_html"]
    # was abweicht, steht in der App genau wie in der Karte (routen/rechnen.auswertung)
    stueck = _auswertung(_karte(client, "select", 1, {feld: "SELECT name FROM kunde"}))
    assert stueck.startswith('<div class="stapel rechnen-sql-vergleich">') and stueck in _in_einer_zeile(daneben["auswertung_html"])
    aufgegeben = _pruefen(client, "select", 1, aufgeben=True).get_json()["auswertung_html"]
    assert "Ergebnis der Musterlösung" in aufgegeben
    assert _auswertung(_karte(client, "select", 1, aufgeben="1")) in _in_einer_zeile(aufgegeben)
    assert _pruefen(client, "select", 1, {feld: a.felder[0].loesung}).get_json()["stufe"] == 3
    assert [z[2] for z in _zeilen(con)] == [0, 0, 0, 0, 1]


def test_pseudocode_testfaelle(client, con):
    a = rechnen.erzeugen("algorithmus", 1)
    feld = a.felder[0].name
    daten = client.get("/api/rechnen/algorithmus?seed=1").get_json()
    assert daten["ausfuehren"] and "formel-text" in daten["merkblatt_html"] and daten["beispieldaten_html"] is None
    lauf = client.post("/api/rechnen/algorithmus/ausfuehren", json={"seed": 1, "eingabe": "AUSGABE 1"}).get_json()
    assert "code-lauf" in lauf["ergebnis_html"]
    kaputt = _pruefen(client, "algorithmus", 1, {feld: "((("})
    assert kaputt.status_code == 400 and "Zeile 1" in kaputt.get_json()["fehler"]
    assert kaputt.get_json()["fehler"].endswith(" Korrigier den Pseudocode oder hol dir die Musterlösung.")
    meldung = escape(kaputt.get_json()["fehler"].removesuffix("."))
    assert f'{meldung}<span class="nur-tastatur"> mit ' in _karte(client, "algorithmus", 1, {feld: "((("})
    falsch = _pruefen(client, "algorithmus", 1, {feld: "AUSGABE 1"}).get_json()
    n = len(a.testfaelle[0])
    assert (falsch["stufe"], falsch["urteil"]) == (1, f"0 von {n} Testfällen bestanden.") and "Dein Programm" in falsch["auswertung_html"]
    karte = _karte(client, "algorithmus", 1, {feld: "AUSGABE 1"})  # dieselbe Tabelle der Testfälle wie in der Karte
    assert falsch["urteil"] in karte and _auswertung(karte).startswith('<div class="tabelle-rahmen code-faelle">')
    assert _auswertung(karte) in _in_einer_zeile(falsch["auswertung_html"])
    richtig = _pruefen(client, "algorithmus", 1, {feld: a.felder[0].loesung}).get_json()
    assert richtig["stufe"] == 3 and richtig["auswertung_html"] is None
    assert _auswertung(_karte(client, "algorithmus", 1, {feld: a.felder[0].loesung})) == ""  # alle bestanden: keine Tabelle, auch im Web
    assert [z[2] for z in _zeilen(con)] == [0, 0, 1, 1]


def test_gemischt_nimmt_faellige(client, con):
    muster = client.get("/api/rechnen/subnetz?seed=1").get_json()
    for art in UMFANG:  # alles im Umfang sicher bis auf eine Art
        if art != "baum":
            con.executemany("INSERT INTO rechenuebung (art, seed, richtig, felder_richtig, felder_gesamt) VALUES (?, 1, 1, 1, 1)", [(art,)] * 5)
    con.commit()
    assert web.faellige(con) == ["baum"] and client.get("/api/rechnen").get_json()["faellig"] == 1
    for _ in range(5):
        daten = client.get("/api/rechnen/gemischt").get_json()
        assert daten["art"] == "baum" and gleiche_gestalt(muster, daten)


def test_sprint_ablauf_punkte_note(client, con, monkeypatch):
    assert beispiel(client.get("/api/rechnen/sprint"), "rechnen-sprint") == {"anzahl": 5, "minuten": 15, "punkte": 20}
    echt = random.Random
    monkeypatch.setattr(random, "Random", lambda *seed: echt(*seed or (1,)))  # fester Zufall: das Beispiel bleibt gleich
    sprint = beispiel(client.get("/api/rechnen/sprint/neu"), "rechnen-sprint-neu")
    monkeypatch.undo()
    arten = [a["art"] for a in sprint["aufgaben"]]
    assert len(arten) == 5 == len(set(arten)) and set(arten) <= set(UMFANG) and sprint["minuten"] == 15
    assert not any(a["ausfuehren"] or a["beispieldaten_html"] for a in sprint["aufgaben"])  # ohne Ausführen, wie im Web
    assert len({tuple(a["art"] for a in client.get("/api/rechnen/sprint/neu").get_json()["aufgaben"]) for _ in range(5)}) > 1

    aufgaben = [rechnen.erzeugen(a["art"], a["seed"]) for a in sprint["aufgaben"]]
    zweite = aufgaben[1].felder[0]
    halb = {zweite.name: zweite.anzeige or "x"}  # zweite: ein Feld (leer richtig gilt nicht für ganz leere Aufgaben)
    rumpf = {"aufgaben": [{"art": a["art"], "seed": a["seed"]} for a in sprint["aufgaben"]], "start": sprint["start"],
             "eingaben": [_paare(_richtig(aufgaben[0])), _paare(halb)]}  # die übrigen drei bleiben leer
    ergebnis = beispiel(client.post("/api/rechnen/sprint/abgeben", json=rumpf), "rechnen-sprint-ergebnis")
    from saku.lernen import simulation
    teil = round(20 * sum(rechnen.pruefen(aufgaben[1], halb).values()) / len(aufgaben[1].felder), 1)
    note = simulation.note(simulation.umrechnen(20 + teil, 100))
    assert ergebnis["punkte_text"] == f"{20 + teil:g} von 100 Punkten".replace(".", ",")
    assert ergebnis["note_text"] == f"Note {note} · {simulation.NOTEN[note]}" and ergebnis["bestanden"] is False
    assert ergebnis["hinweis"].startswith("IHK-Notenschlüssel, bestanden ab 50 Punkten · 0:0") and ergebnis["hinweis"].endswith("min gebraucht")
    assert [a["punkte_text"] for a in ergebnis["aufgaben"]][::2] == ["20 von 20 Punkten", "0 von 20 Punkten", "0 von 20 Punkten"]
    assert all(f["richtig"] for f in ergebnis["aufgaben"][0]["felder"]) and not any(f["richtig"] for f in ergebnis["aufgaben"][4]["felder"])
    assert all("rechnen-weg" in a["rechenweg_html"] for a in ergebnis["aufgaben"])
    assert [a["rechenweg_offen"] for a in ergebnis["aufgaben"]][::2] == [False, True, True]  # volle Punkte: zugeklappt, wie im Web
    zeilen = _zeilen(con)
    assert [z[0] for z in zeilen] == arten and zeilen[0][2] == 1 and not any(z[2] for z in zeilen[2:])
    client.post("/api/rechnen/sprint/abgeben", json=rumpf)  # zweimal abgeschickt zählt einmal, wie im Web
    assert len(_zeilen(con)) == 5
    # dieselbe Abgabe über das Formular im Web: dieselbe Note
    formular = {"a": [f"{a['art']}:{a['seed']}" for a in sprint["aufgaben"]], "start": sprint["start"]}
    formular |= {f"a1-{k}": v for k, v in _richtig(aufgaben[0]).items()} | {f"a2-{k}": v for k, v in halb.items()}
    seite = _in_einer_zeile(client.post("/rechnen/sprint/lauf", data=formular).get_data(as_text=True))
    punkte, _, rest = ergebnis["punkte_text"].partition(" ")  # im Web die Punkte in Tabellenziffern
    assert f'<p class="sprint-punkte"><span class="zahl">{punkte}</span> {rest}</p>' in seite
    assert f'<p class="ueberschrift">{ergebnis["note_text"]}</p>' in seite
    assert re.search(r'<p class="klein gedaempft">IHK-Notenschlüssel, bestanden ab 50 Punkten · 0:0\d min gebraucht</p>', seite)
    assert all(f'<span class="klein zahl">{a["punkte_text"]}</span>' in seite for a in ergebnis["aufgaben"])
    assert seite.count('<details class="kontext" open>') == 4 and seite.count('<details class="kontext" >') == 1
    for kaputt in ({}, {"aufgaben": "x"}, {"aufgaben": [{"art": "gibtsnicht", "seed": 1}]}, {"aufgaben": [{"art": "subnetz", "seed": 10 ** 30}]},
                   {"aufgaben": [{"art": ["subnetz"], "seed": "1"}]}, {"aufgaben": [5]}):
        assert client.post("/api/rechnen/sprint/abgeben", json=kaputt).status_code == 400, kaputt
    ohne_eingaben = client.post("/api/rechnen/sprint/abgeben", json={"aufgaben": [{"art": "subnetz", "seed": 5}], "eingaben": "x", "start": -1})
    assert ohne_eingaben.get_json()["punkte_text"] == "0 von 20 Punkten" and "0 von 100 umgerechnet" in ohne_eingaben.get_json()["hinweis"]


def test_formelsammlung(client):
    daten = beispiel(client.get("/api/rechnen/formeln"), "rechnen-formeln")
    assert [g["name"] for g in daten["gruppen"]] == [g for g, _ in web.arten_je_gruppe()]
    karten = {k["art"]: k for g in daten["gruppen"] for k in g["karten"]}
    assert set(karten) == set(rechnen.ARTEN)
    raid = karten["raid"]
    assert raid["titel"] == rechnen.ARTEN["raid"].titel and raid["text"] == rechnen.ARTEN["raid"].formeln
    assert "formel-text" in raid["formeln_html"] and 'class="formel' in raid["formeln_html"]  # Formeln für KaTeX wie im Web
