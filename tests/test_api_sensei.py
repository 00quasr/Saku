"""Sensei für die App (/api/sensei, docs/API.md): Gespräch, Hilfe an der Karte, Strom, Begriff erklären. Die KI ist immer
die Attrappe aus tests/test_sensei.py (ki_mock), die Aufgaben sind erfunden."""

import re

import pytest

from saku.sensei import client as ki
from saku.web.routen import sensei as web
from tests.api_hilfe import beispiel
from tests.test_niwa import begriffe_anlegen, thema_id
from tests.test_sensei import bereit, ereignisse, ki_mock, teilaufgabe_id  # noqa: F401 (bereit und ki_mock sind Fixtures)


def weg(*args, **kw):
    """Sensei ist nicht erreichbar."""
    raise ki.KiFehler("Claude-API: weg")


def strom(client, anfrage: dict) -> list[tuple[str, str]]:
    """Den Strom zu einer angelegten Anfrage ganz lesen: [(ereignis, daten)]."""
    antwort = client.get(f"/api/sensei/stream/{anfrage['anfrage']}")
    assert antwort.mimetype == "text/event-stream"
    return ereignisse(antwort.get_data(as_text=True))


def test_ohne_schluessel_ist_sensei_aus(client, con, ki_mock):
    daten = beispiel(client.get("/api/sensei"), "sensei-aus")
    assert daten["bereit"] is False and daten["hinweis"] == web.OHNE_SCHLUESSEL and daten["nachrichten"] == []
    assert daten["einleitung"] == web.EINLEITUNG and daten["platzhalter"] == web.BEISPIELFRAGE
    assert re.fullmatch(r"[0-9a-f]{32}", daten["gespraech"])
    antwort = client.post("/api/sensei/tipp", json={"teilaufgabe": 1})
    assert antwort.status_code == 400 and antwort.get_json() == {"fehler": web.OHNE_SCHLUESSEL}
    assert not ki_mock[0]["stream"] and not ki_mock[0]["strukturiert"]
    assert con.execute("SELECT COUNT(*) FROM sensei_nachricht").fetchone()[0] == 0


def test_gespraech_stroemt_und_kommt_vom_server_wieder(client, bereit, con, ki_mock):
    aufrufe, antworten = ki_mock
    leer = client.get("/api/sensei").get_json()
    assert leer["bereit"] is True and leer["hinweis"] is None and leer["nachrichten"] == []
    assert not aufrufe["stream"] and not aufrufe["strukturiert"]  # Öffnen des Reiters kostet nichts
    gespraech = leer["gespraech"]

    antworten["stream"] = ["Erste Zeile mit <b>HTML</b>\n\nSiehe [T1].", " Mehr."]
    anfrage = beispiel(client.post("/api/sensei/chat", json={"frage": " Was kam zu Normalformen? ", "gespraech": gespraech}), "sensei-anfrage")
    assert re.fullmatch(r"[0-9a-f]{32}", anfrage["anfrage"]) and anfrage["titel"] == "Frag Sensei"
    assert anfrage["kennzeichen"] is None and anfrage["hinweis"] is None and anfrage["bewertung"] is None
    assert not aufrufe["stream"]  # erst der Strom ruft Sensei

    roh = client.get(f"/api/sensei/stream/{anfrage['anfrage']}").get_data(as_text=True)
    # unterwegs Markdown, wie Sensei es schreibt, Zeile für Zeile; kein HTML (StromTests.swift liest genau solche Zeilen)
    assert roh.startswith("event: delta\ndata: Erste Zeile mit <b>HTML</b>\ndata: \ndata: Siehe [T1].\n\nevent: fertig\ndata: <!doctype html>\n")
    assert roh.endswith("\n\n")
    liste = ereignisse(roh)
    assert [e for e, _ in liste] == ["delta", "fertig"]
    dokument = liste[1][1]
    assert '<div class="prosa">' in dokument and "&lt;b&gt;HTML&lt;/b&gt;" in dokument and " Mehr." in dokument
    assert '<a class="quelle" href="/keiko/?teilaufgabe=1">Sommer 2023 · Aufgabe 1 a</a>' in dokument
    # jede Anfrage wird einmal abgeholt: kein zweiter Aufruf, kein stiller Neustart
    assert strom(client, anfrage) == [("fehler", web.ABGELAUFEN)] and len(aufrufe["stream"]) == 1

    client.get(f"/api/sensei/stream/{client.post('/api/sensei/chat', json={'frage': 'Und genauer?', 'gespraech': gespraech}).get_json()['anfrage']}").get_data()
    assert [n["role"] for n in aufrufe["stream"][1]["nachrichten"]] == ["user", "assistant", "user"]  # Sensei kennt den Verlauf

    daten = beispiel(client.get("/api/sensei", query_string={"gespraech": gespraech}), "sensei-stand")
    assert daten["gespraech"] == gespraech and [n["von_sensei"] for n in daten["nachrichten"]] == [False, True, False, True]
    assert daten["nachrichten"][0] == {"von_sensei": False, "text": "Was kam zu Normalformen?", "antwort_html": None}
    assert daten["nachrichten"][1]["antwort_html"] == dokument  # dasselbe Dokument wie im Strom: die App lädt es nicht neu
    assert client.get("/api/sensei", query_string={"gespraech": "kaputt"}).get_json()["gespraech"] != "kaputt"


def test_verlauf_zeigt_so_viel_wie_sensei_noch_weiss(client, con):
    gespraech = "b" * 32
    con.executemany("INSERT INTO sensei_nachricht (gespraech, rolle, modus, inhalt) VALUES (?, ?, 'chat', ?)",
                    [(gespraech, "assistant" if n % 2 else "user", f"Nachricht {n}") for n in range(26)])
    con.commit()
    texte = [n["text"] for n in client.get(f"/api/sensei?gespraech={gespraech}").get_json()["nachrichten"]]
    assert texte == [f"Nachricht {n}" for n in range(6, 26)]


@pytest.mark.parametrize("modus, titel, kennzeichen, rolle", [
    ("tipp", "Tipp", None, "schnell"), ("erklaeren", "Erklären", None, "stark"), ("variante", "Ähnliche Übung", web.KI_UEBUNG, "stark")])
def test_hilfe_an_der_karte(client, bereit, con, ki_mock, modus, titel, kennzeichen, rolle):
    aufrufe, _ = ki_mock
    tid = teilaufgabe_id(con, "Ermitteln Sie")
    anfrage = client.post(f"/api/sensei/{modus}", json={"teilaufgabe": tid}).get_json()
    assert (anfrage["titel"], anfrage["kennzeichen"], anfrage["hinweis"], anfrage["bewertung"]) == (titel, kennzeichen, None, None)
    liste = strom(client, anfrage)
    assert liste[0] == ("delta", "Denk an ") and liste[1][0] == "fertig" and "Sommer 2023 · Aufgabe 1 a</a>" in liste[1][1]
    # dieselbe Anfrage wie im Web: Prompt, Modell, Protokoll im Verlauf
    assert aufrufe["stream"][0]["nachrichten"][0]["content"][-1]["text"] == web.prompts.ANWEISUNG[modus]
    assert aufrufe["stream"][0]["optionen"].get("rolle", "stark") == rolle
    gespeichert = con.execute("SELECT rolle, modus, teilaufgabe_id FROM sensei_nachricht ORDER BY id").fetchall()
    assert [tuple(z) for z in gespeichert] == [("user", modus, tid), ("assistant", modus, tid)]


def test_ohne_loesungshinweis_und_thema(client, bereit, con, ki_mock):
    tid = teilaufgabe_id(con, "Ermitteln Sie")
    con.execute("UPDATE teilaufgabe SET loesung_text = NULL, loesung_inhalt = NULL, loesung_bilder = '[]' WHERE id = ?", (tid,))
    con.commit()
    assert client.post("/api/sensei/erklaeren", json={"teilaufgabe": tid}).get_json()["hinweis"] == web.OHNE_LOESUNG
    thema = client.post("/api/sensei/thema", json={"thema": thema_id(con, "Datenbanken")}).get_json()
    assert thema["titel"] == "Thema erklären" and strom(client, thema)[-1][0] == "fertig"
    assert ki_mock[0]["stream"][0]["nachrichten"][0]["content"][-1]["text"] == web.prompts.ANWEISUNG["thema"]


def test_pruefen_schlaegt_vor_und_die_app_uebernimmt(client, bereit, con, ki_mock):
    tid = teilaufgabe_id(con, "Ermitteln Sie")
    daten = beispiel(client.post("/api/sensei/pruefen", json={"teilaufgabe": tid, "antwort": "A-C-E-F"}), "sensei-bewertung")
    assert daten["anfrage"] is None and daten["titel"] == "Antwort prüfen" and daten["hinweis"] is None
    assert daten["bewertung"] == {
        "punkte": 5, "punkte_text": "5 von 6 Punkten", "note": "Note 2 · gut (geschätzt)", "richtig": ["Pfad genannt"],
        "fehlt": ["Dauer"], "hinweis": "Nenne die Dauer.", "vorschlag": 3, "vorschlag_text": "Vorschlag: 5 Punkte · Gewusst"}
    assert "<antwort>\nA-C-E-F\n</antwort>" in ki_mock[0]["strukturiert"][0]["text"] and ki_mock[0]["strukturiert"][0]["rolle"] == "stark"
    assert con.execute("SELECT COUNT(*) FROM bewertung").fetchone()[0] == 0  # nie automatisch übernommen
    assert [tuple(z) for z in con.execute("SELECT text FROM luecke")] == [("Dauer",)]

    # „Übernehmen“ in der App (SenseiUebernahme): die Bewertung zählt mit Senseis Punkten und ist als seine vermerkt
    zustand = client.get(f"/api/keiko/karte?teilaufgabe={tid}").get_json()["zustand"]
    client.post(f"/api/keiko/{tid}/bewerten", json={"zustand": zustand, "ergebnis": daten["bewertung"]["vorschlag"],
                                                    "punkte": daten["bewertung"]["punkte"], "antwort": "A-C-E-F", "quelle": "sensei"})
    assert tuple(con.execute("SELECT ergebnis, punkte, quelle, antwort FROM bewertung").fetchone()) == (3, 5, "sensei", "A-C-E-F")

    ohne = client.post("/api/sensei/pruefen", json={"teilaufgabe": tid, "antwort": " "})
    assert ohne.status_code == 400 and ohne.get_json()["fehler"].startswith("Schreib zuerst deine Antwort")
    assert len(ki_mock[0]["strukturiert"]) == 1


def test_fehler_kommen_als_satz(client, bereit, con, ki_mock):
    aufrufe, antworten = ki_mock
    antworten["stream"] = ki.KiFehler("weg")
    assert strom(client, client.post("/api/sensei/erklaeren", json={"teilaufgabe": 1}).get_json()) == [("fehler", web.NICHT_ERREICHBAR)]
    assert len(aufrufe["stream"]) == 1  # kein Neuversuch

    for modus, rumpf, status, satz in [
            ("chat", {"frage": " "}, 400, "Schreib deine Frage ins Feld, dann antwortet Sensei."),
            ("tipp", {"teilaufgabe": 9999}, 400, "Die Anfrage ist ungültig."), ("tipp", {"teilaufgabe": True}, 400, "Die Anfrage ist ungültig."),
            ("thema", {"thema": 9999}, 400, "Die Anfrage ist ungültig."), ("tipp", None, 400, "Die Anfrage ist ungültig."),
            ("unbekannt", {}, 404, "Das gibt es nicht."), ("fachgespraech", {}, 404, "Das gibt es nicht.")]:
        antwort = client.post(f"/api/sensei/{modus}", json=rumpf)
        assert (antwort.status_code, antwort.get_json()) == (status, {"fehler": satz}), modus
    assert not aufrufe["strukturiert"] and len(aufrufe["stream"]) == 1


def test_pruefen_nicht_erreichbar(client, bereit, con, monkeypatch):
    monkeypatch.setattr(ki, "strukturiert", weg)
    antwort = client.post("/api/sensei/pruefen", json={"teilaufgabe": 1, "antwort": "x"})
    assert antwort.status_code == 503 and antwort.get_json() == {"fehler": web.NICHT_ERREICHBAR}


def test_pause_waehrend_simulation(client, bereit, con, ki_mock):
    con.execute("INSERT INTO simulation (bereich, dauer_min) VALUES ('Planen eines Softwareproduktes', 90)")
    con.commit()
    daten = client.get("/api/sensei").get_json()
    assert daten["bereit"] is False and daten["hinweis"] == web.PAUSIERT
    antwort = client.post("/api/sensei/chat", json={"frage": "Hallo?"})
    assert antwort.status_code == 400 and antwort.get_json() == {"fehler": web.PAUSIERT}
    assert not ki_mock[0]["stream"] and not ki_mock[0]["strukturiert"]


def test_abgebrochener_strom_behaelt_die_teilantwort(client, bereit, con, ki_mock):
    """„Abbrechen“ in der App schließt die Verbindung: Der schon bezahlte Text bleibt im Verlauf, nichts startet neu."""
    anfrage = client.post("/api/sensei/erklaeren", json={"teilaufgabe": 1}).get_json()
    antwort = client.get(f"/api/sensei/stream/{anfrage['anfrage']}", buffered=False)
    assert next(iter(antwort.response)) == b"event: delta\ndata: Denk an \n\n"
    antwort.close()
    gespeichert = con.execute("SELECT rolle, modus, inhalt FROM sensei_nachricht ORDER BY id").fetchall()
    assert [tuple(z) for z in gespeichert] == [("user", "erklaeren", "Erklären"), ("assistant", "erklaeren", "Denk an ")]
    assert len(ki_mock[0]["stream"]) == 1


def test_begriff_erklaeren(app, client, con, ki_mock, monkeypatch):
    aufrufe, antworten = ki_mock
    antworten["begriff"] = {"erklaerung": "Verweist auf einen **Primärschlüssel**."}
    fremd = begriffe_anlegen(con)
    aus = client.post(f"/api/begriffe/{fremd}/erklaeren")
    assert aus.status_code == 400 and aus.get_json() == {"fehler": "Sensei ist aus: Es fehlt der API-Schlüssel."}
    assert not aufrufe["strukturiert"]

    app.config["SENSEI_BEREIT"] = True
    with monkeypatch.context() as einmal:
        einmal.setattr(ki, "strukturiert", weg)
        fort = client.post(f"/api/begriffe/{fremd}/erklaeren")
        assert fort.status_code == 503 and fort.get_json() == {"fehler": "Claude-API: weg"}  # derselbe Satz wie im Web
    assert client.get(f"/api/begriffe/{fremd}").get_json()["erklaerung_html"] is None
    daten = beispiel(client.post(f"/api/begriffe/{fremd}/erklaeren"), "sensei-erklaerung")
    assert "<strong>Primärschlüssel</strong>" in daten["erklaerung_html"] and "sensei-blase" in daten["erklaerung_html"]
    assert aufrufe["strukturiert"][0]["zweck"] == "begriff" and "Fremdschlüssel" in aufrufe["strukturiert"][0]["text"]
    # gespeichert: die Notiz zeigt sie ab jetzt, ein zweiter Tipp kostet nichts
    assert client.get(f"/api/begriffe/{fremd}").get_json()["erklaerung_html"] == daten["erklaerung_html"]
    assert client.post(f"/api/begriffe/{fremd}/erklaeren").get_json() == daten and len(aufrufe["strukturiert"]) == 1
    assert client.post("/api/begriffe/9999/erklaeren").status_code == 404
