"""Grundwissen und Verlauf für die App (/api/keiko/grundwissen, /api/keiko/verlauf, docs/API.md): dieselben Karten, Sätze und
Zeilen wie in der Web-Oberfläche, als JSON (Demo-Daten, erfundene Begriffe)."""

import re
from datetime import date, datetime, time, timedelta, timezone

from saku import db
from saku.lernen import karten
from saku.web import create_app
from saku.web.routen import keiko
from tests.api_hilfe import beispiel
from tests.demo_daten import anlegen
from tests.test_grundwissen import BEGRIFFE

HTMX = {"HX-Request": "true"}
RIESIG = int("9" * 30)  # größer als 2^63: Python nimmt es als int, SQLite nicht


def _begriffe(con, namen=tuple(BEGRIFFE)) -> dict[str, int]:
    ids = {}
    for name in namen:
        erklaerung, teilaufgabe = BEGRIFFE[name]
        ids[name] = con.execute("INSERT INTO begriff (name, slug, erklaerung) VALUES (?, ?, ?)",
                                (name, name.lower().replace(" ", "-"), erklaerung)).lastrowid
        con.execute("INSERT INTO teilaufgabe_begriff VALUES (?, ?)", (teilaufgabe, ids[name]))
    con.commit()
    return ids


def _status(con, begriff_id: int) -> str | None:
    zeile = con.execute("SELECT status FROM begriff_karte WHERE begriff_id = ?", (begriff_id,)).fetchone()
    return zeile and zeile[0]


def test_begriff_aufdecken_und_bewerten(client, con):
    ids = _begriffe(con)
    daten = beispiel(client.get("/api/keiko/grundwissen"), "grundwissen-karte")
    assert (daten["zustand"], daten["umgekehrt"], daten["etikett"]) == ({"runde": []}, False, "Grundwissen · 0 fällig · 7 neu")
    assert daten["rueckmeldung"] is None and daten["abschluss"] is None
    karte, b_id = daten["karte"], ids["Bubblesort"]  # alle neu und gleich häufig: nach Namen
    assert (karte["id"], karte["name"], karte["status"], karte["haeufigkeit"]) == (b_id, "Bubblesort", "neu", "1× in deinen Prüfungen")
    assert karte["definition_html"].startswith("<!doctype html>") and "Vertauscht benachbarte Elemente" in karte["definition_html"]
    assert karte["fundstellen"] == {"titel": "Fundstellen unter Themen", "pfad": f"/niwa/?begriff={b_id}"}
    assert (karte["frage"], karte["optionen"], karte["hinweis"]) == (None, [], None)
    # dieselbe Karte und dieselben Sätze wie in der Web-Oberfläche
    seite = client.get("/keiko/grundwissen").get_data(as_text=True)
    assert f"/keiko/grundwissen/{b_id}/bewerten" in seite and daten["etikett"] in seite and karte["haeufigkeit"] in seite

    weiter = client.post(f"/api/keiko/grundwissen/{b_id}/bewerten", json={"zustand": daten["zustand"], "ergebnis": 3}).get_json()
    assert weiter["zustand"] == {"runde": [b_id]} and weiter["karte"]["name"] == "Fremdschlüssel" and weiter["rueckmeldung"] is None
    assert weiter["etikett"] == "Grundwissen · 0 fällig · 6 neu" and _status(con, b_id) == "gelb"
    falsch = client.post(f"/api/keiko/grundwissen/{ids['Fremdschlüssel']}/bewerten", json={"zustand": weiter["zustand"], "ergebnis": 1}).get_json()
    assert falsch["zustand"] == {"runde": [b_id, ids["Fremdschlüssel"]]} and _status(con, ids["Fremdschlüssel"]) == "rot"


def test_umgekehrt_waehlen_mit_rueckmeldung(client, con):
    ids = _begriffe(con)
    daten = beispiel(client.get("/api/keiko/grundwissen?modus=umgekehrt"), "grundwissen-umgekehrt")
    karte, b_id = daten["karte"], ids["Bubblesort"]
    assert (daten["umgekehrt"], daten["etikett"]) == (True, "Grundwissen umgekehrt · 0 fällig · 7 neu")
    # der Name ist die Antwort: Er steht nur unter den Begriffen zur Wahl
    assert (karte["id"], karte["name"], karte["haeufigkeit"], karte["fundstellen"]) == (b_id, None, None, None)
    assert (karte["frage"], karte["hinweis"]) == ("Welcher Begriff ist gemeint?", None)
    namen = [o["name"] for o in karte["optionen"]]
    assert len(namen) == 4 and {"id": b_id, "name": "Bubblesort"} in karte["optionen"] and namen == sorted(namen, key=str.casefold)
    assert karte["frage"] in client.get("/keiko/grundwissen?modus=umgekehrt").get_data(as_text=True)

    richtig = beispiel(client.post(f"/api/keiko/grundwissen/{b_id}/bewerten", json={"zustand": daten["zustand"], "wahl": b_id}),
                       "grundwissen-gewaehlt")
    assert richtig["rueckmeldung"] == {"richtig": True, "text": "Richtig: Bubblesort."} and richtig["umgekehrt"] is True
    assert richtig["zustand"] == {"runde": [b_id]} and richtig["karte"]["optionen"] and _status(con, b_id) == "gelb"
    zweite = richtig["karte"]["id"]
    falsch = client.post(f"/api/keiko/grundwissen/{zweite}/bewerten", json={"zustand": richtig["zustand"], "wahl": b_id}).get_json()
    assert falsch["rueckmeldung"] == {"richtig": False, "text": "Gesucht war Fremdschlüssel, nicht Bubblesort."}
    assert _status(con, zweite) == "rot"
    unbekannt = client.post(f"/api/keiko/grundwissen/{ids['Join']}/bewerten", json={"wahl": -1}).get_json()
    assert unbekannt["rueckmeldung"] == {"richtig": False, "text": "Gesucht war Join."}

    # die Definition kommt ohne den gesuchten Namen
    for name, i in ids.items():
        if name != "Primärschlüssel":
            karten.begriff_bewerten(con, i, 3)
    verdeckt = client.get("/api/keiko/grundwissen?modus=umgekehrt").get_json()["karte"]
    assert verdeckt["id"] == ids["Primärschlüssel"] and "Ein … kennzeichnet jeden Datensatz" in verdeckt["definition_html"]
    assert "Primärschlüssel" not in verdeckt["definition_html"]


def test_abschluss_und_zu_wenig_begriffe(client, con):
    leer = beispiel(client.get("/api/keiko/grundwissen"), "grundwissen-abschluss")
    assert leer["karte"] is None and leer["abschluss"] == {
        "titel": "Noch keine Begriffs-Karten.", "text": "Die Definitionen entstehen mit python -m saku analyse --schritt wissen.",
        "weiter": [{"titel": "Zu Heute", "pfad": "/"}, {"titel": "Aufgaben üben", "pfad": "/keiko/"}]}
    assert leer["abschluss"]["titel"] in client.get("/keiko/grundwissen").get_data(as_text=True)

    b_id = _begriffe(con, ["Join"])["Join"]
    allein = client.get("/api/keiko/grundwissen?modus=umgekehrt").get_json()
    assert (allein["karte"]["optionen"], allein["karte"]["hinweis"]) == ([], "Für die Auswahl braucht es mindestens zwei Begriffe.")
    fertig = client.post(f"/api/keiko/grundwissen/{b_id}/bewerten", json={"zustand": allein["zustand"], "ergebnis": 2}).get_json()
    assert fertig["karte"] is None and (fertig["abschluss"]["titel"], fertig["abschluss"]["text"]) == ("Grundwissen für heute geschafft.", None)

    # Üben verweist am Ende einer Runde auf Grundwissen
    assert client.get("/api/keiko/karte?modus=fehler").get_json()["abschluss"]["weiter"][-1] == {"titel": "Grundwissen", "pfad": "/keiko/grundwissen"}


def test_lernstand_wie_in_der_web_oberflaeche(tmp_path):
    """Dieselben Schritte über die Schnittstelle und über die Formulare der Web-Oberfläche: gleiche Karten, gleiche Zeilen."""
    schritte = [("ergebnis", 1), ("ergebnis", 3), ("wahl", "richtig"), ("wahl", "falsch"), ("ergebnis", 2), ("wahl", "richtig")]

    def frisch(name: str):
        (tmp_path / name).mkdir()
        anlegen(tmp_path / name)
        con = db.verbinden(tmp_path / name / "saku.db")
        _begriffe(con)
        app = create_app(tmp_path / name)
        app.config["TESTING"] = True
        return app.test_client(), con

    def werte(schritt: tuple, b_id: int) -> dict:
        art, wert = schritt
        return {art: wert if art == "ergebnis" else b_id if wert == "richtig" else b_id % len(BEGRIFFE) + 1}

    app, con_app = frisch("app")
    daten, karten_app = app.get("/api/keiko/grundwissen").get_json(), []
    for schritt in schritte:
        b_id = daten["karte"]["id"]
        karten_app.append(b_id)
        antwort = app.post(f"/api/keiko/grundwissen/{b_id}/bewerten", json={"zustand": daten["zustand"]} | werte(schritt, b_id))
        assert antwort.status_code == 200
        daten = antwort.get_json()

    web, con_web = frisch("web")
    html, karten_web = web.get("/keiko/grundwissen").get_data(as_text=True), []
    for schritt in schritte:
        b_id = int(re.search(r"/keiko/grundwissen/(\d+)/bewerten", html)[1])
        karten_web.append(b_id)
        antwort = web.post(f"/keiko/grundwissen/{b_id}/bewerten", headers=HTMX,
                           data={"runde": re.search(r'name="runde" value="([^"]*)"', html)[1]} | werte(schritt, b_id))
        assert antwort.status_code == 200
        html = antwort.get_data(as_text=True)

    def lernstand(con) -> list:
        return [tuple(z) for z in con.execute("SELECT begriff_id, status, serie, faellig_am IS NULL FROM begriff_karte ORDER BY begriff_id")]

    assert karten_app == karten_web and len(set(karten_app)) == len(schritte)
    assert lernstand(con_app) == lernstand(con_web)
    status = {z[0]: z[1] for z in lernstand(con_app)}
    assert [status[b] for b in karten_app] == ["rot", "gelb", "gelb", "rot", "gelb", "gelb"]
    assert daten["zustand"]["runde"] == [int(n) for n in re.search(r'name="runde" value="([^"]*)"', html)[1].split(",")]
    con_app.close()
    con_web.close()


def test_kaputte_eingaben_enden_nie_mit_500(client, con):
    b_id = _begriffe(con)["Join"]
    adresse = f"/api/keiko/grundwissen/{b_id}/bewerten"
    for rumpf in ({"ergebnis": "3"}, {"ergebnis": True}, {"ergebnis": 7}, {"ergebnis": 2.5}, {"ergebnis": None}, {"ergebnis": RIESIG},
                  {"ergebnis": [3]}, {"wahl": "1"}, {"wahl": True}, {"wahl": RIESIG}, {}, [3]):
        assert client.post(adresse, json=rumpf).status_code == 400, rumpf
    assert client.post(adresse, data="kein JSON").status_code == 400
    assert client.post("/api/keiko/grundwissen/999/bewerten", json={"ergebnis": 3}).get_json() == {"fehler": "Die Anfrage ist ungültig."}
    # auch das Formular der Web-Oberfläche: eine Wahl, die SQLite nicht fasst, bewertet nichts
    assert client.post(f"/keiko/grundwissen/{b_id}/bewerten", data={"wahl": RIESIG}, headers=HTMX).status_code == 400
    assert con.execute("SELECT COUNT(*) FROM begriff_karte").fetchone()[0] == 0
    for zustand in ("runde", [1], {"runde": "12"}, {"runde": [RIESIG, "x", None, 2.5, True, b_id]}):
        assert client.post(adresse, json={"zustand": zustand, "ergebnis": 3}).status_code == 200, zustand
    assert client.get("/api/keiko/grundwissen?modus=quatsch&runde=x").get_json()["umgekehrt"] is False


def _am(tage_zurueck: int) -> datetime:
    return datetime.combine(date.today() - timedelta(days=tage_zurueck), time(12)).astimezone(timezone.utc)


def test_verlauf_nach_tagen_mit_filter_und_seiten(client, con, monkeypatch):
    leer = beispiel(client.get("/api/keiko/verlauf"), "verlauf-leer")
    assert leer == {"rueckblick": None, "filter": [], "tage": [], "naechste_seite": None,
                    "leer": "Noch keine Bewertung. Was du übst, steht hier Tag für Tag."}

    karten.bewerten(con, 1, 1, jetzt=_am(1), dauer_s=120)
    karten.bewerten(con, 1, 3, jetzt=_am(0), quelle="sensei", punkte=5)
    karten.bewerten(con, 2, 2, jetzt=_am(0), quelle="simulation")
    daten = beispiel(client.get("/api/keiko/verlauf"), "verlauf")
    assert daten["leer"] is None and daten["naechste_seite"] is None
    assert daten["filter"] == [
        {"ergebnis": None, "titel": "Alle", "zeichen": None, "anzahl": 3, "gewaehlt": True},
        {"ergebnis": 1, "titel": "Nicht gewusst", "zeichen": "✗", "anzahl": 1, "gewaehlt": False},
        {"ergebnis": 2, "titel": "Teilweise", "zeichen": "~", "anzahl": 1, "gewaehlt": False},
        {"ergebnis": 3, "titel": "Gewusst", "zeichen": "✓", "anzahl": 1, "gewaehlt": False}]
    heute, gestern = daten["tage"]
    assert (heute["name"], heute["datum"], gestern["name"]) == ("Heute", date.today().isoformat(), "Gestern")
    assert heute["summe"] == "2 Bewertungen · 2 Teilaufgaben · ✓ 1 · ~ 1 · ✗ 0"
    assert heute["summe_vorlesen"] == "2 Bewertungen · 2 Teilaufgaben · gewusst 1 · teilweise 1 · nicht gewusst 0"
    assert gestern["summe"] == "1 Bewertung · 1 Teilaufgabe · ✓ 0 · ~ 0 · ✗ 1 · etwa 2 min"
    assert heute["bewertungen"] == [
        {"uhrzeit": "12:00", "kennung": "Sommer 2023 · Aufgabe 1 b", "bereich": "Planen eines Softwareproduktes", "ergebnis": 2,
         "zeichen": "~", "wort": "teilweise", "punkte": None, "quelle": "Simulation", "pfad": "/keiko/?teilaufgabe=2"},
        {"uhrzeit": "12:00", "kennung": "Sommer 2023 · Aufgabe 1 a", "bereich": "Planen eines Softwareproduktes", "ergebnis": 3,
         "zeichen": "✓", "wort": "gewusst", "punkte": "5 / 6", "quelle": "Sensei", "pfad": "/keiko/?teilaufgabe=1"}]
    assert (gestern["bewertungen"][0]["zeichen"], gestern["bewertungen"][0]["quelle"]) == ("✗", "selbst")
    assert daten["rueckblick"]["zahlen"][0] == {"zahl": "3", "text": "Bewertungen", "zusatz": "↑ Vorwoche 0"}
    # dieselben Sätze wie in der Web-Oberfläche
    seite = re.sub(r"<[^>]+>|\s+", " ", client.get("/keiko/verlauf").get_data(as_text=True))
    assert "2 Bewertungen · 2 Teilaufgaben" in seite and "etwa 2 min" in seite and "5 / 6" in seite

    falsch = client.get("/api/keiko/verlauf?ergebnis=1").get_json()
    assert [t["name"] for t in falsch["tage"]] == ["Gestern"] and [f["gewaehlt"] for f in falsch["filter"]] == [False, True, False, False]
    assert falsch["tage"][0]["summe"] == gestern["summe"] and falsch["rueckblick"] is not None
    nichts = client.get("/api/keiko/verlauf?ergebnis=2&seite=1").get_json()
    assert (nichts["tage"], nichts["leer"], nichts["rueckblick"]) == ([], "Keine Bewertung mit diesem Ergebnis.", None)

    # Seiten: ältere Bewertungen auf der nächsten, der Rückblick nur auf der ersten
    monkeypatch.setattr(keiko, "VERLAUF_SEITE", 2)
    erste = client.get("/api/keiko/verlauf").get_json()
    assert ([t["name"] for t in erste["tage"]], erste["naechste_seite"]) == (["Heute"], 1)
    zweite = client.get("/api/keiko/verlauf?seite=1").get_json()
    assert ([t["name"] for t in zweite["tage"]], zweite["naechste_seite"], zweite["rueckblick"]) == (["Gestern"], None, None)

    # was nicht mehr im Umfang ist, bleibt im Verlauf, aber ohne Verweis: Üben könnte es nicht öffnen
    db.setze_einstellung(con, "teil", "AP1")
    assert {b["pfad"] for t in client.get("/api/keiko/verlauf").get_json()["tage"] for b in t["bewertungen"]} == {None}

    assert client.get("/api/keiko/verlauf?seite=x&ergebnis=7").get_json()["filter"][0]["gewaehlt"] is True
    zu_gross = client.get(f"/api/keiko/verlauf?seite={RIESIG}")
    assert zu_gross.status_code == 400 and "fehler" in zu_gross.get_json()
