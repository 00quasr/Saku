"""Schnittstelle der App für Heute und den Fahrplan: dieselben Zahlen und Sätze wie die Seiten (Demo-Daten, erfundene Prüfungen)."""

import html
import re
from datetime import date, datetime, time, timedelta, timezone

from saku import config, db
from saku.lernen import karten
from saku.lernen.tagesziel import ihk_termine
from saku.web import create_app
from tests.api_hilfe import beispiel


def _mittag(tag: date) -> datetime:
    return datetime.combine(tag, time(12)).astimezone(timezone.utc)


def _text(client, pfad: str) -> str:
    """Seite der Web-Oberfläche ohne Tags, Leerraum zusammengezogen: so stehen ihre Sätze da wie in der Schnittstelle."""
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", client.get(pfad).get_data(as_text=True))))


def _html(client, pfad: str) -> str:
    """Seite der Web-Oberfläche mit Tags, Leerraum zusammengezogen: für Sätze, in denen das Web eine Zahl in Tabellenziffern setzt."""
    return " ".join(client.get(pfad).get_data(as_text=True).split())


def _gelernt(con):
    """Gestern drei Teilaufgaben gewusst, heute zwei nicht: Lernserie, Rückblick, Fehlerkorb, dazu eine Lücke und eine Rechenaufgabe."""
    gestern = date.today() - timedelta(days=1)
    for t_id in (1, 2, 3):
        karten.bewerten(con, t_id, 3, jetzt=_mittag(gestern))
    for t_id in (4, 5, 4):
        karten.bewerten(con, t_id, 1)
    con.execute("INSERT INTO luecke (teilaufgabe_id, text, operator) VALUES (4, 'Die Multiplizitäten fehlen.', 'nennen')")
    con.execute("INSERT INTO rechenuebung (art, seed, richtig, felder_richtig, felder_gesamt) VALUES ('subnetz', 1, 1, 1, 1)")
    con.commit()


def test_heute_zeigt_dasselbe_wie_die_seite(client, con):
    _gelernt(con)
    daten = beispiel(client.get("/api/heute"), "heute")
    seite = _text(client, "/")
    assert daten["leer"] is False and daten["gruss"] in seite and daten["datum"] in seite
    assert daten["satz"] in seite and daten["satz"].endswith("Minuten.")
    assert daten["weiter"] == {"titel": "Los geht’s", "pfad": "/keiko/"}
    assert daten["knoepfe"] == [{"titel": "Fehlerkorb · 2", "pfad": "/keiko/?modus=fehler"}]
    assert daten["termin"] == {"tage": 60, "text": "Tage bis zur AP2", "datum": daten["termin"]["datum"], "vorschlaege": []}
    assert daten["termin"]["datum"] in seite
    ziel = daten["ziel"]
    assert (ziel["erledigt"], ziel["neu_offen"], ziel["wdh_offen"], ziel["fehlerkorb"], ziel["erreicht"]) == (2, 8, 3, 2, False)
    assert f"{ziel['erledigt']} von {ziel['ziel']} erledigt" in seite and ziel["minuten"] == 38
    assert daten["rechnen"] == {"text": "Rechnen 1 / 5", "pfad": "/rechnen/gemischt", "gerechnet": 1, "ziel": 5}
    reife = daten["reife"]
    assert (reife["gruen"], reife["gelb"], reife["rot"], reife["neu"]) == (0, 3, 2, 9) and reife["satz"] in seite
    assert reife["prozent"] > 0 and reife["mankai"] is False
    station = daten["station"]
    assert station["titel"] == "Projektmanagement" and station["pfad"] == "/michi/1" and station["text"] in seite
    # Stationen ohne Teilaufgaben im Umfang gelten als bestanden
    assert station["steine"] == ["aktuell", "offen", "fertig", "offen", "offen", "offen", "fertig"] and station["anzahl"] == 7
    assert daten["lernserie"]["tage"] == 2 and daten["lernserie"]["text"] == "2 Tage in Folge" in seite
    assert [t["uebungen"] for t in daten["lernserie"]["woche"]] == [0, 0, 0, 0, 0, 3, 4]  # heute zählt die Rechenaufgabe mit
    assert daten["themen"][0]["name"] == "Modellierung mit UML" and daten["themen"][0]["pfad"].startswith("/keiko/?thema=")
    assert daten["luecken"] == [{"operator": "Nennen", "thema": "Modellierung mit UML", "anzahl": 1,
                                 "beispiel": "Die Multiplizitäten fehlen.", "pfad": daten["themen"][0]["pfad"]}]
    woche = daten["rueckblick"]
    assert [(z["zahl"], z["text"]) for z in woche["zahlen"]] == [("6", "Bewertungen"), ("0", "sicher geworden"), ("50 %", "gewusst ✓"), ("1", "gerechnet")]
    assert woche["zahlen"][0]["zusatz"] == "↑ Vorwoche 0" and woche["zahlen"][3]["zusatz"] == "100 % richtig"
    assert woche["staerkstes"]["name"] == "Projektmanagement" and woche["schwaechstes"]["text"] == "0 % ✓"
    assert all(f'<span class="zahl">{z["zahl"]}</span> {z["text"]}' in seite_html for z in woche["zahlen"]
               for seite_html in (_html(client, "/"), _html(client, "/keiko/verlauf")))  # derselbe Rückblick auf Heute und im Verlauf
    assert '<span class="klein gedaempft"><span aria-hidden="true">↑</span> Vorwoche 0</span>' in _html(client, "/")
    assert daten["simulation"] is None
    # Sätze mit Zahl: im Web steht die Zahl in Tabellenziffern, die App bekommt denselben Satz ohne Markup
    html_ = _html(client, "/")
    assert '<p class="kachel-zahl"><span class="zahl">2</span> Tage in Folge</p>' in html_
    assert '<span lang="ja" aria-hidden="true">算</span> Rechnen <span class="zahl">1 / 5</span>' in html_
    assert '<a class="btn held-zweit" data-size="lg" href="/keiko/?modus=fehler">Fehlerkorb · 2</a>' in html_
    assert f'title="{daten["lernserie"]["woche"][-1]["text"]}"' in html_ and "<" not in str({k: v for k, v in daten.items()})
    db.setze_einstellung(con, "rechnen_ziel", "0")  # ohne Rechen-Tagesziel: was heute gerechnet wurde
    assert client.get("/api/heute").get_json()["rechnen"] == {"text": "Heute gerechnet: 1 · 100 %", "pfad": "/rechnen/", "gerechnet": 1, "ziel": 0}
    assert '<span lang="ja" aria-hidden="true">算</span> Heute gerechnet: <span class="zahl">1 · 100 %</span> →</a>' in _html(client, "/")


def test_heute_ohne_gelerntes_und_tagesziel_erreicht(client, con):
    daten = client.get("/api/heute").get_json()
    assert daten["knoepfe"] == [] and daten["luecken"] == [] and daten["rueckblick"] is None
    assert daten["satz"] == "10 neue Teilaufgaben, etwa 40 Minuten." and daten["lernserie"]["text"] == "0 Tage in Folge"
    assert daten["reife"]["satz"] == "Zählt die Punkte, die bei dir sicher sitzen."
    for t_id in range(1, 15):
        karten.bewerten(con, t_id, 3)
    daten = client.get("/api/heute").get_json()
    assert daten["ziel"]["erreicht"] and daten["satz"] == "Für heute ist alles geschafft." in _text(client, "/")
    assert daten["weiter"] == {"titel": "Weiter üben", "pfad": "/keiko/?extra=1"}
    assert '<p class="held-satz"> Für heute ist alles geschafft. <span lang="ja">お疲れ様</span>. </p>' in _html(client, "/")
    assert 'href="/keiko/?extra=1">Weiter üben <kbd' in _html(client, "/")
    # Prüfungsreife: alles sicher, dann zwei bestandene Simulationen in Folge
    for t_id in range(1, 15):
        karten.bewerten(con, t_id, 3)
    assert client.get("/api/heute").get_json()["reife"]["satz"] == "Fast da: noch zwei bestandene Simulationen in Folge." in _text(client, "/")
    con.executemany("INSERT INTO simulation (bereich, dauer_min, beendet_am, punkte_erreicht, punkte_moeglich, note, bestanden) "
                    "VALUES ('x', 90, datetime('now'), 90, 100, 2, 1)", [()] * 2)
    con.commit()
    reife = client.get("/api/heute").get_json()["reife"]
    assert reife["mankai"] and reife["satz"] == "Volle Blüte, prüfungsreif"  # ohne Punkt: steht im Web hinter dem Kanji
    assert '<span lang="ja" aria-hidden="true">満開</span> Volle Blüte, prüfungsreif</span></p>' in _html(client, "/")


def test_heute_auf_leerer_datenbank(tmp_path):
    db.init(config.db_pfad(tmp_path))
    daten = beispiel(create_app(tmp_path).test_client().get("/api/heute"), "heute_leer")
    assert daten["leer"] is True and daten["station"] is None and daten["themen"] == [] and daten["ziel"]["ziel"] == 0
    assert daten["termin"]["tage"] is None and daten["rueckblick"] is None and daten["rechnen"]["text"] == "Rechnen 0 / 5"


def test_fahrplan_auf_leerer_datenbank(tmp_path):
    """Ohne Teilaufgaben zeigt der Fahrplan wie Heute nur, wie es losgeht: leer statt lauter Nullen."""
    db.init(config.db_pfad(tmp_path))
    client = create_app(tmp_path).test_client()
    daten = beispiel(client.get("/api/fahrplan"), "fahrplan_leer")
    assert daten["leer"] is True and daten["gewinn"] == [] and daten["abdeckung"]["bereiche"] == [] and daten["meilensteine"] == []
    assert client.get("/api/heute").get_json()["leer"] is True and "Noch gibt es keine Teilaufgaben" in _text(client, "/fahrplan")


def test_termin_eintragen(client, con):
    db.setze_einstellung(con, "pruefungstermin", "")
    termin = client.get("/api/heute").get_json()["termin"]
    assert termin == {"tage": None, "text": "Wann ist deine AP2?", "datum": None, "vorschlaege": ihk_termine("AP2")}
    for rumpf in ({"datum": "bald"}, {"datum": ""}, {}, ["2099-01-01"]):
        antwort = client.post("/api/heute/termin", json=rumpf)
        assert antwort.status_code == 400 and antwort.get_json() == {"fehler": "Das ist kein gültiges Datum."}
    in_zehn = (date.today() + timedelta(days=10)).isoformat()
    daten = client.post("/api/heute/termin", json={"datum": in_zehn}).get_json()
    assert daten == client.get("/api/heute").get_json()  # die Antwort ist Heute mit dem neuen Termin
    assert daten["termin"]["tage"] == 10 and db.einstellung(con, "pruefungstermin") == in_zehn
    assert daten["ziel"]["neu"] == 10  # drei Lerntage vor dem Puffer, das Mindestziel reicht

    db.setze_einstellung(con, "pruefungstermin", (date.today() - timedelta(days=1)).isoformat())
    assert client.get("/api/heute").get_json()["termin"]["text"] == "Der Termin liegt hinter dir." in _text(client, "/")
    db.setze_einstellung(con, "teil", "AP1")  # jeder Prüfungsteil hat seinen eigenen Termin
    assert client.get("/api/heute").get_json()["termin"]["text"] == "Wann ist deine AP1?"
    client.post("/api/heute/termin", json={"datum": in_zehn})
    assert db.einstellung(con, "pruefungstermin_ap1") == in_zehn


def test_fahrplan_zeigt_dasselbe_wie_die_seite(client, con):
    _gelernt(con)
    daten = beispiel(client.get("/api/fahrplan"), "fahrplan")
    seite = _text(client, "/fahrplan")
    assert daten["leer"] is False and daten["titel"] == "Bis zur AP2" in seite and daten["hinweis"] is None
    assert "<" not in str(daten)  # kein Markup der Seite in den Sätzen
    html_ = _html(client, "/fahrplan")  # das Web setzt die Zahl in Tabellenziffern, der Satz ist derselbe
    prozent, _, rest = daten["abdeckung"]["satz"].partition(" % ")
    assert f'<p class="kachel-zahl"><span class="zahl">{prozent} %</span> {rest}</p>' in html_
    assert all(f'<dt class="etikett">{k["etikett"]}</dt><dd class="fahrplan-zahl zahl">{k["zahl"]}</dd><dd class="klein">{k["text"]}</dd>' in html_
               for k in daten["kennzahlen"])
    assert '<p class="kachel-zahl"><span class="zahl">3</span> neue am Tag</p>' in html_ and daten["tempo"]["titel"] == "3 neue am Tag"
    assert [(k["etikett"], k["zahl"], k["text"]) for k in daten["kennzahlen"]] == [
        ("Bis zur Prüfung", "60", "Tage"), ("Lerntage", "53", "nach 7 Tagen Puffer"), ("Tempo heute", "10", "neue laut Tagesziel")]
    assert daten["spanne"] == 14 and len(daten["prognose"]) == 14
    heute = daten["prognose"][0]
    assert heute["heute"] and heute["tag"] == date.today().isoformat() and heute["neu"] == 8 and heute["text"] in seite
    assert heute["text"].startswith("Heute, ") and heute["text"].endswith(": 3 Wiederholungen, 8 neue")
    assert not any(t["pruefung"] for t in daten["prognose"])
    assert daten["abdeckung"]["satz"] in seite and daten["abdeckung"]["text"].endswith("96 P.")
    bereich = daten["abdeckung"]["bereiche"][0]
    assert bereich["name"] == "Planen eines Softwareproduktes" and bereich["text"] in seite
    assert bereich["themen"][0]["text"] in seite and bereich["themen"][0]["pfad"].startswith("/keiko/?thema=")
    assert bereich["sicher"] + bereich["aufbau"] + bereich["nie"] == 100
    for thema in daten["gewinn"]:
        assert thema["text"] in seite and thema["punkte"] in seite and thema["pfad"].startswith("/keiko/?thema=")
    assert "zuletzt Sommer 2024" in daten["gewinn"][0]["text"] or "zuletzt Winter 2023/24" in daten["gewinn"][0]["text"]
    meilensteine = {m["uid"]: m for m in daten["meilensteine"]}
    assert meilensteine["pruefung-ap2"]["titel"] == "Prüfung AP2"
    assert meilensteine["pruefung-ap2"]["datum"] == f"{date.today() + timedelta(days=60):%d.%m.%Y}"
    assert meilensteine["alle-gesehen"]["titel"] == "alle Teilaufgaben einmal gesehen" and "puffer" in meilensteine

    lang = client.get("/api/fahrplan?tage=30").get_json()
    assert lang["spanne"] == 30 and len(lang["prognose"]) == 30
    db.setze_einstellung(con, "pruefungstermin", (date.today() + timedelta(days=5)).isoformat())
    pruefung = client.get("/api/fahrplan").get_json()["prognose"][5]
    assert pruefung["pruefung"] and pruefung["text"].endswith(", Prüfung") and pruefung["text"] in _text(client, "/fahrplan")


def test_tempo_in_denselben_saetzen_wie_die_seite(client, con):
    """Die Sätze zum Tempo formuliert routen/heute.tempo_saetze für die Seite und die App: jeder Fall steht auch auf der Seite."""
    heute = date.today()

    def tempo(erwartet: str) -> dict:
        t, seite = client.get("/api/fahrplan").get_json()["tempo"], _text(client, "/fahrplan")
        for teil in ("titel", "satz", "klein", "hinweis"):
            assert t[teil] is None or t[teil] in seite, (teil, t[teil])
        assert erwartet in " ".join(filter(None, t.values())), t
        return t

    assert tempo("Für deinen Termin reichen 1 am Tag.")["titel"] == "Noch kein Tempo."
    for t_id in (1, 2, 3):
        karten.bewerten(con, t_id, 3, jetzt=_mittag(heute - timedelta(days=1)))
    karten.bewerten(con, 4, 3, jetzt=_mittag(heute - timedelta(days=3)))
    t = tempo("56 Tage vor der Prüfung. Danach bleibt Zeit für Wiederholungen und Simulationen.")
    assert t["titel"] == "2 neue am Tag" and t["klein"].startswith("Schnitt der letzten 2 Lerntage · noch 10 neue · letzter Lerntag")
    assert t["hinweis"] is None

    db.setze_einstellung(con, "pruefungstermin", (heute + timedelta(days=10)).isoformat())
    tempo(f"6 Tage vor der Prüfung. Mit 4 am Tag schaffst du es bis {heute + timedelta(days=2):%d.%m.%Y}.")
    db.setze_einstellung(con, "pruefungstermin", (heute + timedelta(days=4)).isoformat())
    tempo("am Tag der Prüfung.")
    db.setze_einstellung(con, "pruefungstermin", (heute + timedelta(days=3)).isoformat())
    tempo("1 Tag nach der Prüfung.")
    db.setze_einstellung(con, "pruefungstermin", "")
    t = tempo(f"Bei 2 neuen am Tag bist du am {heute + timedelta(days=4):%d.%m.%Y} durch.")
    assert t["hinweis"] == "Trag deinen Prüfungstermin ein, dann vergleicht Saku dein Tempo mit dem Termin."
    assert ('<p class="klein"><a href="/einstellungen#termin">Trag deinen Prüfungstermin ein</a>, dann vergleicht Saku dein Tempo mit dem '
            'Termin.</p>') in _html(client, "/fahrplan")
    fahrplan = client.get("/api/fahrplan").get_json()
    assert fahrplan["kennzahlen"] == [] and fahrplan["hinweis"] == "Noch kein Prüfungstermin." in _text(client, "/fahrplan")

    con.execute("DELETE FROM bewertung")
    con.execute("DELETE FROM karte")
    con.commit()
    karten.bewerten(con, 1, 3, jetzt=_mittag(heute - timedelta(days=3)))
    karten.bewerten(con, 1, 3, jetzt=_mittag(heute - timedelta(days=1)))  # ein Lerntag nur mit Wiederholung: Schnitt 0,5
    assert tempo("Bei 0,5 neuen am Tag")["klein"] == "Schnitt der letzten 2 Lerntage · noch 13 neue"
    for t_id in range(2, 15):
        karten.bewerten(con, t_id, 3, jetzt=_mittag(heute - timedelta(days=1)))
    assert tempo("Jetzt zählen die Wiederholungen.")["titel"] == "Alles einmal gesehen."
