"""Üben für die App (/api/keiko, docs/API.md): dieselbe Runde wie in der Web-Oberfläche, als JSON (Demo-Daten, erfundene Aufgaben)."""

import json
import re

from saku import db
from saku.web import create_app
from tests.api_hilfe import beispiel
from tests.demo_daten import _wahl, anlegen

HTMX = {"HX-Request": "true"}


def _id(con, text: str) -> int:
    return con.execute("SELECT id FROM teilaufgabe WHERE text LIKE ?", (f"%{text}%",)).fetchone()[0]


def _mit_antwort(con, antwort: dict, text: str = "Führen Sie eine Nutzwertanalyse") -> int:
    """Erfundenes Antwortformat an eine Demo-Teilaufgabe hängen (wie aus dem Schritt aufbereiten)."""
    t_id = _id(con, text)
    con.execute("UPDATE teilaufgabe SET antwort = ? WHERE id = ?", (json.dumps(antwort), t_id))
    con.commit()
    return t_id


def test_karte_der_tagesrunde(client):
    daten = beispiel(client.get("/api/keiko/karte"), "keiko-karte")
    assert daten["zustand"] == {"modus": None, "themen": [], "muster": None, "runde": [], "extra": False, "start": daten["zustand"]["start"]}
    assert daten["rundenname"] == "Weiterlernen" and (daten["erledigt"], daten["gesamt"]) == (0, 10)
    assert daten["abschluss"] is None and daten["rueckmeldung"] is None
    karte, t = daten["karte"], daten["karte"]["teilaufgabe"]
    # dieselbe Karte wie in der Web-Oberfläche
    assert f'data-sensei-teilaufgabe="{t["id"]}"' in client.get("/keiko/").get_data(as_text=True)
    assert re.fullmatch(r"\w+ \d{4} · Aufgabe \d \w", t["kennung"]) and t["punkte_text"].endswith(" Punkte") and t["status"] == "neu"
    assert t["aufgabe_html"].startswith("<!doctype html>") and 'class="ausschnitt"' in t["aufgabe_html"]
    assert "Ausgangssituation" in t["kontext_html"] and "Einleitung zu Aufgabe" in t["kontext_html"]
    assert t["antwort"] == {"art": "frei", "optionen": [], "ziele": [], "einheit": "", "vorlage": "", "zeilen": [], "sandbox": False}
    assert t["pruefbar"] is False and karte["markiert"] is False
    assert karte["stand"] == "Neu" and karte["warum"] == "neu aus dem Tagesziel" and len(karte["thema_pfad"]) == 2


def test_filter_und_direkt_geoeffnet(client, con):
    leer = client.get("/api/keiko/karte?modus=fehler").get_json()
    assert leer["karte"] is None and leer["abschluss"]["art"] == "leer" and leer["rundenname"] == "Fehlerkorb"
    assert leer["abschluss"]["titel"] == "Der Fehlerkorb ist leer. Gerade wackelt nichts."
    assert {"titel": "Neue Teilaufgaben · 14", "pfad": "/keiko/?modus=neu"} in leer["abschluss"]["weiter"]
    assert leer["abschluss"]["weiter"][0] == {"titel": "Zu Heute", "pfad": "/"}

    thema = con.execute("SELECT id FROM thema WHERE name = 'Netzplan'").fetchone()[0]
    runde = client.get(f"/api/keiko/karte?thema={thema}").get_json()
    assert runde["rundenname"] == "Netzplan" and runde["zustand"]["themen"] == [thema] and (runde["erledigt"], runde["gesamt"]) == (0, 2)
    assert runde["karte"]["warum"] == "Runde „Netzplan“"
    assert [o["name"] for o in runde["karte"]["operatoren"]] == ["Ermitteln"]
    # „Kam so ähnlich auch dran“ als Verweis in den Bereich Üben
    assert runde["karte"]["aehnlich"] == [{"titel": "Sommer 2023 · 1 b", "pfad": f"/keiko/?teilaufgabe={_id(con, 'Gesamtpuffer')}"}]

    direkt = client.get(f"/api/keiko/karte?teilaufgabe={_id(con, 'Sequenzdiagramm')}&modus=fehler").get_json()
    assert direkt["karte"]["teilaufgabe"]["kennung"] == "Sommer 2023 · Aufgabe 2 b" and direkt["karte"]["warum"] == "direkt geöffnet"
    fehlt = client.get("/api/keiko/karte?teilaufgabe=999")
    assert fehlt.status_code == 404 and "fehler" in fehlt.get_json()


def test_runde_bis_zum_tagesziel(client, con):
    daten = client.get("/api/keiko/karte").get_json()
    erste = daten["karte"]["teilaufgabe"]["id"]
    for n in range(1, 11):
        t_id = daten["karte"]["teilaufgabe"]["id"]
        antwort = client.post(f"/api/keiko/{t_id}/bewerten", json={"zustand": daten["zustand"], "ergebnis": 3, "antwort": " Meine Antwort "})
        daten = beispiel(antwort, "keiko-bewertet" if n == 1 else "keiko-abschluss") if n in (1, 10) else antwort.get_json()
        assert daten["zustand"]["runde"][-1] == t_id and len(daten["zustand"]["runde"]) == n
        assert re.search(r"Aufgabe \d \w: wieder dran ", daten["rueckmeldung"])
    # Demo: das Mindestziel sind 10; danach der Abschluss samt Rückmeldung zur letzten Karte
    assert daten["karte"] is None and daten["zustand"]["start"] is None
    abschluss = daten["abschluss"]
    assert (abschluss["art"], abschluss["titel"], abschluss["text"]) == ("tagesziel", "Tagesziel geschafft.", "Gute Arbeit.")
    assert abschluss["weiter"][0] == {"titel": "Weiter üben", "pfad": "/keiko/?extra=1"}
    assert (abschluss["lernserie"], abschluss["lernserie_text"]) == (1, "Tag in Folge gelernt")
    zeile = con.execute("SELECT ergebnis, quelle, antwort, dauer_s FROM bewertung WHERE teilaufgabe_id = ?", (erste,)).fetchone()
    assert tuple(zeile)[:3] == (3, "selbst", "Meine Antwort") and zeile["dauer_s"] is not None
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 10
    assert con.execute("SELECT status FROM karte WHERE teilaufgabe_id = ?", (erste,)).fetchone()[0] == "gelb"

    extra = client.get("/api/keiko/karte?extra=1").get_json()
    assert extra["rundenname"] == "Extra-Runde" and extra["zustand"]["extra"] is True and (extra["erledigt"], extra["gesamt"]) == (0, 4)
    # zweimal „Gewusst“ in Folge: sicher
    client.post(f"/api/keiko/{erste}/bewerten", json={"ergebnis": 3})
    sicher = client.get("/api/keiko/karte?modus=fehler").get_json()["abschluss"]["sicher_heute"]
    assert sicher == [{"titel": con.execute("SELECT termin || ' · Aufgabe ' || aufgabe_nr || ' ' || kennung FROM v_teilaufgabe "
                                            "WHERE teilaufgabe_id = ?", (erste,)).fetchone()[0], "pfad": f"/keiko/?teilaufgabe={erste}"}]


def test_sicher_geworden_und_fehlerkorb_in_der_rueckmeldung(client):
    t_id = client.get("/api/keiko/karte").get_json()["karte"]["teilaufgabe"]["id"]
    falsch = client.post(f"/api/keiko/{t_id}/bewerten", json={"ergebnis": 1}).get_json()
    assert re.search(r": wieder dran in \d+ min · liegt im Fehlerkorb$", falsch["rueckmeldung"])
    karte = client.get(f"/api/keiko/karte?teilaufgabe={t_id}").get_json()["karte"]
    assert karte["stand"] == "Fehlerkorb · zuletzt ✗ heute · noch 2× „Gewusst“ bis sicher"
    assert karte["stand_vorlesen"] == "Fehlerkorb · zuletzt nicht gewusst heute · noch 2× „Gewusst“ bis sicher"
    assert karte["teilaufgabe"]["status"] == "rot"
    client.post(f"/api/keiko/{t_id}/bewerten", json={"ergebnis": 3})
    assert client.post(f"/api/keiko/{t_id}/bewerten", json={"ergebnis": 3}).get_json()["rueckmeldung"].startswith("Sicher. Das sitzt. ")


def test_lernstand_wie_in_der_web_oberflaeche(tmp_path):
    """Dieselben Schritte über die Schnittstelle und über die Formulare der Web-Oberfläche: gleiche Karten, gleiche Zeilen."""
    schritte = [("bewerten", {"ergebnis": 1}), ("bewerten", {"ergebnis": 1, "punkte": 4, "antwort": "Eigene Antwort"}), ("ueberspringen", {}),
                ("zurueck", {}), ("bewerten", {"ergebnis": 2}), ("zurueck", {}), ("bewerten", {"ergebnis": 3}), ("markieren", {})]

    def frisch(name: str):
        (tmp_path / name).mkdir()
        anlegen(tmp_path / name)
        app = create_app(tmp_path / name)
        app.config["TESTING"] = True
        return app.test_client(), db.verbinden(tmp_path / name / "saku.db")

    def pfad(schritt: str, t_id: int) -> str:
        return "/keiko/zurueck" if schritt == "zurueck" else f"/keiko/{t_id}/{schritt}"

    app, con_app = frisch("app")
    daten, karten_app = app.get("/api/keiko/karte").get_json(), []
    for schritt, werte in schritte:
        t_id = daten["karte"]["teilaufgabe"]["id"]
        karten_app.append(t_id)
        antwort = app.post("/api" + pfad(schritt, t_id), json={"zustand": daten["zustand"], **werte})
        assert antwort.status_code == 200
        daten = daten if schritt == "markieren" else antwort.get_json()

    web, con_web = frisch("web")
    html, karten_web = web.get("/keiko/").get_data(as_text=True), []
    for schritt, werte in schritte:
        t_id = int(re.search(r'data-sensei-teilaufgabe="(\d+)"', html).group(1))
        karten_web.append(t_id)
        formular = {name: re.search(rf'name="{name}" value="([^"]*)"', html).group(1) for name in ("runde", "start")}
        antwort = web.post(pfad(schritt, t_id), data=formular | werte, headers=HTMX)
        assert antwort.status_code == 200
        html = html if schritt == "markieren" else antwort.get_data(as_text=True)

    def lernstand(con) -> list:
        return [tuple(z) for sql in (
            "SELECT teilaufgabe_id, status, serie, markiert, faellig_am IS NULL FROM karte ORDER BY teilaufgabe_id",
            "SELECT teilaufgabe_id, ergebnis, quelle, antwort, punkte, dauer_s IS NULL FROM bewertung ORDER BY id") for z in con.execute(sql)]

    assert karten_app == karten_web
    assert lernstand(con_app) == lernstand(con_web) and len(lernstand(con_app)) == 7  # vier Karten (eine nur markiert), drei Bewertungen
    con_app.close()
    con_web.close()


def test_zurueck_nimmt_die_bewertung_zurueck(client, con):
    daten = client.get("/api/keiko/karte").get_json()
    t_id = daten["karte"]["teilaufgabe"]["id"]
    weiter = client.post(f"/api/keiko/{t_id}/bewerten", json={"zustand": daten["zustand"], "ergebnis": 3}).get_json()
    zurueck = client.post("/api/keiko/zurueck", json={"zustand": weiter["zustand"]}).get_json()
    assert zurueck["karte"]["teilaufgabe"]["id"] == t_id and zurueck["zustand"]["runde"] == [] and zurueck["rueckmeldung"] is None
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 0
    assert con.execute("SELECT status FROM karte WHERE teilaufgabe_id = ?", (t_id,)).fetchone()[0] == "neu"
    # ganz am Anfang gibt es kein Zurück
    anfang = client.post("/api/keiko/zurueck", json={"zustand": zurueck["zustand"]})
    assert anfang.status_code == 400 and anfang.get_json() == {"fehler": "Die Anfrage ist ungültig."}

    # Überspringen bewertet nichts; Zurück danach lässt die Bewertung davor stehen
    client.post(f"/api/keiko/{t_id}/bewerten", json={"zustand": daten["zustand"], "ergebnis": 1})
    naechste = client.post(f"/api/keiko/{t_id + 1}/ueberspringen", json={"zustand": {"runde": [t_id], "modus": "neu"}}).get_json()
    assert naechste["zustand"]["runde"] == [t_id, t_id + 1] and naechste["zustand"]["modus"] == "neu"
    assert naechste["karte"]["teilaufgabe"]["id"] not in (t_id, t_id + 1)
    client.post("/api/keiko/zurueck", json={"zustand": naechste["zustand"]})
    assert [tuple(z) for z in con.execute("SELECT teilaufgabe_id, ergebnis FROM bewertung")] == [(t_id, 1)]


def test_markieren(client, con):
    t_id = _id(con, "Gesamtpuffer")
    assert beispiel(client.post(f"/api/keiko/{t_id}/markieren"), "keiko-markiert") == {"markiert": True}
    assert client.get(f"/api/keiko/karte?teilaufgabe={t_id}").get_json()["karte"]["markiert"] is True
    assert client.get("/api/keiko/karte?modus=markiert").get_json()["karte"]["teilaufgabe"]["id"] == t_id
    assert client.post(f"/api/keiko/{t_id}/markieren").get_json() == {"markiert": False}
    assert con.execute("SELECT markiert, status FROM karte WHERE teilaufgabe_id = ?", (t_id,)).fetchone()[:] == (0, "neu")
    assert client.post("/api/keiko/999/markieren").status_code == 404


def test_loesung_mit_stichpunkt_abgleich(client, con):
    t_id = _id(con, "Whitebox-Testverfahren")
    ohne = client.get(f"/api/keiko/{t_id}/loesung").get_json()
    assert ohne["abgleich"] is None and 'alt="Lösungshinweis zu Winter 2023/24 · Aufgabe 2 c"' in ohne["loesung_html"]
    daten = beispiel(client.post(f"/api/keiko/{t_id}/loesung", json={"antwort": "Ich kenne die Zweigüberdeckung."}), "keiko-loesung")
    abgleich = daten["abgleich"]
    assert abgleich["titel"] == "Stichpunkte der Musterlösung: 1 von 2 erkannt · verlangt waren 2"
    assert (abgleich["vorschlag"], abgleich["vorschlag_text"]) == (2, "Vorschlag: Teilweise (2)")
    assert [p["erkannt"] for p in abgleich["punkte"]] == [False, True]
    assert abgleich["punkte"][1]["teile"] == [{"text": "Zweigüberdeckung", "treffer": True}]
    # kurz geht es auch in der Adresse, lang nur im Rumpf
    assert client.get(f"/api/keiko/{t_id}/loesung?antwort=Zweigüberdeckung").get_json()["abgleich"]["vorschlag"] == 2
    lang = client.post(f"/api/keiko/{t_id}/loesung", json={"antwort": "Anweisungsüberdeckung und Zweigüberdeckung. " * 300})
    assert lang.get_json()["abgleich"]["vorschlag"] == 3
    assert client.get("/api/keiko/999/loesung").status_code == 404


def test_auswahl_pruefen(client, con):
    t_id = _mit_antwort(con, _wahl("einfach", ["Anbieter A", "Anbieter B"], ["2"]))
    antwort = client.get(f"/api/keiko/karte?teilaufgabe={t_id}").get_json()["karte"]["teilaufgabe"]
    assert antwort["pruefbar"] is True and antwort["antwort"]["art"] == "einfach"
    assert antwort["antwort"]["optionen"] == [{"wert": "1", "text": "Anbieter A"}, {"wert": "2", "text": "Anbieter B"}]
    assert "richtig" not in antwort["antwort"]  # die Lösung bleibt auf dem Server

    falsch = beispiel(client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": {"wahl": ["1"]}}), "keiko-pruefung")
    assert (falsch["ergebnis"], falsch["urteil"], falsch["punkte"], falsch["punkte_text"]) == (1, "Leider falsch.", 0, "0 von 8 Punkten")
    assert falsch["marken"] == [{"wert": "1", "richtig": False, "hinweis": None}, {"wert": "2", "richtig": True, "hinweis": None}]
    assert falsch["zusammenfassung"] == "Gewählt: 1" and falsch["hinweise"] == [] and falsch["vergleich_html"] is None
    assert "Lösungshinweis" in falsch["loesung_html"]
    richtig = client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": {"wahl": ["2"]}}).get_json()
    assert (richtig["ergebnis"], richtig["punkte_text"]) == (3, "8 von 8 Punkten")
    assert richtig["marken"] == [{"wert": "1", "richtig": None, "hinweis": None}, {"wert": "2", "richtig": True, "hinweis": None}]

    # der übernommene Vorschlag geht mit Punkten und Zusammenfassung in den Verlauf, wie ↵ im Web
    client.post(f"/api/keiko/{t_id}/bewerten", json={"ergebnis": 3, "punkte": richtig["punkte"], "antwort": richtig["zusammenfassung"]})
    assert con.execute("SELECT ergebnis, punkte, antwort FROM bewertung").fetchone()[:] == (3, 8.0, "Gewählt: 2")

    frei = client.post(f"/api/keiko/{_id(con, 'Gesamtpuffer')}/pruefen", json={"eingabe": {"text": "3 Tage"}})
    assert frei.status_code == 400 and "fehler" in frei.get_json()


def test_antwortarten_als_daten(client, con):
    def karte_und_pruefung(antwort: dict, eingabe: dict, name: str | None = None) -> tuple[dict, dict]:
        t_id = _mit_antwort(con, antwort)
        karte = client.get(f"/api/keiko/karte?teilaufgabe={t_id}")
        karte = beispiel(karte, name) if name else karte.get_json()
        return karte["karte"]["teilaufgabe"]["antwort"], client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": eingabe}).get_json()

    feld, p = karte_und_pruefung(_wahl("mehrfach", ["Kosten", "Farbe", "Service"], ["1", "3"]), {"wahl": ["1", "2", "3"]})
    assert feld["art"] == "mehrfach" and (p["ergebnis"], p["urteil"], p["punkte"]) == (2, "Teilweise richtig.", 4)
    assert [m["richtig"] for m in p["marken"]] == [True, False, True]

    feld, p = karte_und_pruefung(_wahl("reihenfolge", ["Gewichten", "Kriterien wählen", "Bewerten"], ["B", "A", "C"]) | {
        "optionen": [{"wert": w, "text": t} for w, t in (("A", "Gewichten"), ("B", "Kriterien wählen"), ("C", "Bewerten"))]},
        {"position": [{"wert": "A", "platz": "2"}, {"wert": "B", "platz": "3"}, {"wert": "C", "platz": "3"}]})
    assert feld["art"] == "reihenfolge" and p["zusammenfassung"] == "Gewählt: A=2, B=3, C=3"
    assert p["marken"] == [{"wert": "A", "richtig": True, "hinweis": "Platz 2"}, {"wert": "B", "richtig": False, "hinweis": "Platz 1"},
                           {"wert": "C", "richtig": True, "hinweis": "Platz 3"}]

    feld, p = karte_und_pruefung(_wahl("zuordnung", ["Preis", "Support"], ["1=2", "2=1"], ziele=["weich", "hart"]),
                                 {"ziel": [{"wert": "1", "ziel": "2"}, {"wert": "2", "ziel": "2"}]}, "keiko-karte-zuordnung")
    assert feld["art"] == "zuordnung" and feld["ziele"] == [{"wert": "1", "text": "weich"}, {"wert": "2", "text": "hart"}]
    assert p["ergebnis"] == 2 and p["marken"] == [{"wert": "1", "richtig": True, "hinweis": None}, {"wert": "2", "richtig": False, "hinweis": None}]

    feld, p = karte_und_pruefung(_wahl("zahl", [], ["7.4"], einheit="Punkte"), {"zahl": "7,5 Punkte"})
    assert (feld["art"], feld["einheit"]) == ("zahl", "Punkte")
    assert p["ergebnis"] == 1 and p["marken"] == [{"wert": "zahl", "richtig": False, "hinweis": "Richtig: 7.4 Punkte"}]
    assert client.post(f"/api/keiko/{_id(con, 'Nutzwertanalyse')}/pruefen", json={"eingabe": {"zahl": "7,4"}}).get_json()["marken"][0] == {
        "wert": "zahl", "richtig": True, "hinweis": None}
    _mit_antwort(con, {"art": "zahl", "richtig": ["3"]})  # ältere Aufbereitung ohne Einheit
    assert client.post(f"/api/keiko/{_id(con, 'Nutzwertanalyse')}/pruefen", json={"eingabe": {"zahl": "4"}}).get_json()["marken"][0]["hinweis"] == "Richtig: 3"

    # Tabelle zum Ausfüllen: leere Zellen sind Eingabefelder; Code mit vorgegebenem Gerüst; beides bewertet man selbst
    vorlage = "| Kriterium | Gewicht |\n|---|---|\n| Preis | |\n| Service | |"
    t_id = _mit_antwort(con, _wahl("tabelle", [], []) | {"vorlage": vorlage})
    tabelle = beispiel(client.get(f"/api/keiko/karte?teilaufgabe={t_id}"), "keiko-karte-tabelle")["karte"]["teilaufgabe"]
    assert tabelle["antwort"]["zeilen"] == [["Kriterium", "Gewicht"], ["Preis", ""], ["Service", ""]] and tabelle["pruefbar"] is False
    _mit_antwort(con, _wahl("code", [], []) | {"vorlage": "summe = 0\n"})
    code = client.get(f"/api/keiko/karte?teilaufgabe={t_id}").get_json()["karte"]["teilaufgabe"]["antwort"]
    assert (code["art"], code["vorlage"], code["sandbox"]) == ("code", "summe = 0\n", False)
    # ohne Optionen bleibt nur Freitext, wie im Antwortfeld der Web-Oberfläche; fehlende Felder kommen leer
    for antwort in (_wahl("einfach", [], ["1"]), {"art": "einfach", "richtig": ["1"]}):
        _mit_antwort(con, antwort)
        assert client.get(f"/api/keiko/karte?teilaufgabe={t_id}").get_json()["karte"]["teilaufgabe"]["antwort"] == {
            "art": "frei", "optionen": [], "ziele": [], "einheit": "", "vorlage": "", "zeilen": [], "sandbox": False}


def test_sql_sandbox(client, con):
    t_id = _id(con, "Anzahl Artikel je Lager")
    karte = beispiel(client.get(f"/api/keiko/karte?teilaufgabe={t_id}"), "keiko-karte-sql")["karte"]["teilaufgabe"]
    assert (karte["antwort"]["art"], karte["antwort"]["sandbox"], karte["pruefbar"]) == ("sql", True, True)

    tabellen = beispiel(client.get(f"/api/keiko/{t_id}/tabellen"), "keiko-sql")["ergebnis_html"]
    assert tabellen.startswith("<!doctype html>") and "Beispieldaten" in tabellen and "Schraube" in tabellen
    ergebnis = client.post(f"/api/keiko/{t_id}/sql", json={"antwort": "SELECT ort FROM lager WHERE id = 2"}).get_json()["ergebnis_html"]
    assert "1 Zeile" in ergebnis and "Süd" in ergebnis and "Nord" not in ergebnis
    kaputt = client.post(f"/api/keiko/{t_id}/sql", json={"antwort": "SELEKT 1"})
    assert kaputt.status_code == 400 and "SELEKT" in kaputt.get_json()["fehler"]

    richtig = client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": {"text": "SELECT lager_id, COUNT(id) FROM artikel GROUP BY lager_id"}}).get_json()
    assert (richtig["ergebnis"], richtig["marken"], richtig["vergleich_html"]) == (3, None, None)
    assert richtig["zusammenfassung"].startswith("SELECT lager_id")
    falsch = beispiel(client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": {"text": "SELECT lager_id FROM artikel"}}), "keiko-pruefung-sql")
    assert falsch["ergebnis"] < 3 and falsch["hinweise"] and "Erwartet" in falsch["vergleich_html"]
    laeuft_nicht = client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": {"text": "SELECT FROM"}})
    assert laeuft_nicht.status_code == 400 and laeuft_nicht.get_json()["fehler"].endswith("Korrigier die Anweisung oder lass dir die Lösung zeigen.")
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 0  # Prüfen und Ausführen bewerten nichts

    ohne = _id(con, "Gesamtpuffer")
    assert client.get(f"/api/keiko/{ohne}/tabellen").status_code == 404
    assert client.post(f"/api/keiko/{ohne}/sql", json={"antwort": "SELECT 1"}).status_code == 404


def test_kaputte_eingaben_enden_nie_mit_500(client, con):
    t_id = _mit_antwort(con, _wahl("zuordnung", ["Preis"], ["1=2"], ziele=["weich", "hart"]))
    riesig = int("9" * 30)
    for ergebnis in ("3", True, 7, 2.5, None, riesig, [3]):
        assert client.post(f"/api/keiko/{t_id}/bewerten", json={"ergebnis": ergebnis}).status_code == 400, ergebnis
    assert client.post(f"/api/keiko/{t_id}/bewerten", data="kein JSON").status_code == 400
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 0
    for zustand in ("runde", [1], {"runde": "12", "themen": 3, "modus": ["fehler"], "muster": {}, "extra": "ja", "start": "jetzt"},
                    {"runde": [riesig, "x", None, 2.5, True]}):
        for adresse in (f"/api/keiko/{t_id}/ueberspringen", f"/api/keiko/{t_id}/bewerten", "/api/keiko/zurueck"):
            assert client.post(adresse, json={"zustand": zustand, "ergebnis": 3, "punkte": float("nan")}).status_code in (200, 400), (adresse, zustand)
    for eingabe in ("x", [1], {"wahl": "12", "zahl": 7, "position": [1, "a", {"wert": 1}], "ziel": {"1": "2"}, "text": 5}, {"ziel": [{"wert": "1", "ziel": 2}]}):
        assert client.post(f"/api/keiko/{t_id}/pruefen", json={"eingabe": eingabe}).status_code == 200, eingabe
    assert client.post(f"/api/keiko/{t_id}/loesung", json={"antwort": ["x"]}).status_code == 200
    assert client.get(f"/api/keiko/karte?teilaufgabe={riesig}&thema=x&muster=-1&modus=quatsch").status_code in (200, 400, 404)
