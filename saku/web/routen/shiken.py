"""Shiken 試験: Prüfungssimulation mit Timer, Selbstbewertung, Note und Stempel. Was die Seiten rechnen und sagen, steht in
Funktionen, die auch die Schnittstelle der App benutzt (saku/web/routen/api/shiken.py)."""

import json
import math
import re
import uuid
from datetime import datetime
from itertools import groupby
from pathlib import Path

import pymupdf
from flask import Blueprint, abort, current_app, redirect, render_template, request, url_for
from markupsafe import Markup
from werkzeug.datastructures import MultiDict

from saku.lernen import antwort, hochrechnung, karten, probepruefung, simulation, stichpunkte
from saku.web import db, ganzzahl

bp = Blueprint("shiken", __name__, url_prefix="/shiken")

QUELLEN = {"eingabe": "deine Angabe", "simulation": "letzte Simulation", "lernstand": "Lernstand",
           "probepruefung": "Schätzung: Schnitt der letzten 3 Probeprüfungen"}
URTEIL = {True: "bestanden", False: "nicht bestanden", None: "noch offen"}


def komma(zahl: float) -> str:
    """Punkte deutsch geschrieben wie das Makro punkte: „6“, „4,5“."""
    return f"{zahl:g}".replace(".", ",")


def _anzahl(n: int, ein: str, mehrere: str) -> str:
    return f"{n} {ein if n == 1 else mehrere}"


def simulation_oder_404(con, sim_id: int):
    simulation.laufende(con)  # beendet abgelaufene Simulationen
    sim = con.execute("SELECT * FROM simulation WHERE id = ?", (sim_id,)).fetchone()
    if sim is None:
        abort(404)
    return sim


def teilaufgaben(con, sim_id: int) -> list[dict]:
    """Die Teilaufgaben der Simulation samt eigener Antwort und vergebener Punkte.
    „eigene“, nicht „antwort“: antwort ist das Antwortformat der Teilaufgabe (Optionen, Vorlage)."""
    zeilen = con.execute("SELECT teilaufgabe_id, antwort, punkte_erreicht FROM simulation_teilaufgabe "
                         "WHERE simulation_id = ? ORDER BY position", (sim_id,)).fetchall()
    eigenes = {z["teilaufgabe_id"]: dict(z) for z in zeilen}
    return [t | {"eigene": eigenes[t["id"]]["antwort"], "erreicht": eigenes[t["id"]]["punkte_erreicht"],
                 "eingabe": _eingabe(t["antwort"], eigenes[t["id"]]["antwort"])}
            for t in karten.lade(con, list(eigenes))]


def mit_vorschlag(con, sim_id: int) -> list[dict]:
    """Teilaufgaben mit dem, was Saku selbst prüft: anklickbare und SQL mit Sandbox (auto, Punkte stehen dann schon im Feld),
    bei Freitext nur ein Hinweis aus dem Stichpunkt-Abgleich; die Punkte vergibt dort der Nutzer. Dazu die Zeile unter jeder
    Teilaufgabe: „von 8“, nach der Auswertung „4 von 8“ und ob das die automatische Bewertung war."""
    teile = teilaufgaben(con, sim_id)
    for t in teile:
        t["auto"] = auto = antwort.vorschlag(con, t, t["eingabe"], t["eigene"])
        t["stichpunkte"] = None if auto else stichpunkte.fuer_teilaufgabe(t, t["eigene"])
        t["von"] = f"von {komma(t['punkte'] or 0)}"
        t["erreicht_text"] = f"{komma(t['erreicht'] or 0)} {t['von']}"
        t["bewertet"] = auto and ("automatisch bewertet" if auto["punkte"] == t["erreicht"]
                                  else f"selbst bewertet, automatisch wären es {komma(auto['punkte'])}")
    return teile


def _eingabe(format_: dict | None, eigene: str | None) -> dict | None:
    """Gespeicherte Eingabe einer automatisch prüfbaren Teilaufgabe (JSON aus antwort.eingabe).
    None bei freien Antworten, auch bei einem Freitext von früher, damit er sichtbar bleibt."""
    if not antwort.pruefbar(format_):
        return None
    if not eigene:
        return antwort.eingabe(MultiDict())
    try:
        wert = json.loads(eigene)
    except ValueError:
        return None
    return wert if isinstance(wert, dict) else None


def antworten_speichern(con, sim, werte: list[tuple[int, str | None]]) -> None:
    """Antworten je Teilaufgabe (Text, bei anklickbaren JSON) bleiben änderbar, bis die Simulation ausgewertet ist
    (auch kurz nach Ablauf der Zeit)."""
    if sim["note"] is not None:
        return
    con.executemany("UPDATE simulation_teilaufgabe SET antwort = ? WHERE simulation_id = ? AND teilaufgabe_id = ?",
                    [(wert, sim["id"], t_id) for t_id, wert in werte])
    con.commit()


def _antworten_aus_formular() -> list[tuple[int, str | None]]:
    """Anklickbare Teilaufgaben melden sich mit antwort-<id>-art (leere Auswahl schickt sonst nichts) und
    werden als JSON gespeichert, damit die Auswertung sie prüfen kann."""
    werte = [(t_id, wert if wert.strip() else None)  # Einrückung bleibt (Pseudocode)
             for name, wert in request.form.items() if name.startswith("antwort-") and (t_id := ganzzahl(name[8:])) is not None]
    for name in request.form:
        if (treffer := re.fullmatch(r"antwort-(\d+)-art", name)) and (t_id := ganzzahl(treffer[1])) is not None:
            werte.append((t_id, json.dumps(antwort.eingabe(request.form, f"antwort-{treffer[1]}-"))))
    return werte


def gespeichert() -> str:
    return f"Gespeichert um {datetime.now():%H:%M}"


def hochrechnung_stand(con) -> dict:
    """hochrechnung.stand mit dem, was Seite und App davon zeigen: ganze Punkte, Gewicht, Quelle und Urteil in Worten und
    je möglicher Ergänzungsprüfung ein Satz."""
    h = hochrechnung.stand(con)

    def ganz(punkte: float | None) -> int | None:
        return None if punkte is None else int(round(punkte))
    for z in h["zeilen"]:
        z |= {"gewicht_text": f"{int(100 * z['gewicht'])} %", "punkte": ganz(z["wert"]), "eigene_punkte": ganz(z["eigen"]),
              "quelle_text": QUELLEN.get(z["quelle"], "fehlt noch")}
    namen = {z["schluessel"]: z["name"] for z in h["zeilen"]}
    return h | {
        "erklaerung": "Gewichtung nach der Ausbildungsverordnung 2020. Die schriftlichen Bereiche schätzt Saku aus deiner letzten "
                      "Simulation, sonst aus dem Lernstand, die AP1 aus deinen Probeprüfungen. Eigene Werte überschreiben die Schätzung.",
        "punkte": ganz(h["gesamt"]), "note_text": None if h["gesamt"] is None else f"Punkte · Note {h['note']}", "urteil": URTEIL[h["bestanden"]],
        "ergaenzungen": [f"Mündliche Ergänzungsprüfung in {namen[k]} möglich: mit {math.ceil(muendlich)} Punkten im Mündlichen "
                         "wäre der Bereich ausreichend (schriftlich zählt doppelt)." for k, muendlich in h["ergaenzung"].items()],
    }


def _im_verlauf(s) -> dict:
    """Zeile im Verlauf: ausgewertet mit Punkten, Note und Ergebnis, sonst was noch aussteht."""
    if s["note"]:
        return {"stand": "fertig", "note_text": f"{s['note']} · {simulation.NOTEN[s['note']]}",
                "ergebnis": "Bestanden" if s["bestanden"] else "Noch nicht"}
    return {"stand": "offen", "ergebnis": "Auswertung offen"} if s["beendet_am"] else {"stand": "laeuft", "ergebnis": "Läuft"}


def uebersicht(con) -> dict:
    """Alles für die Übersicht: wählbare Prüfungsbereiche und der WiSo-Schnelltest mit ihren Eckdaten, Verlauf, laufende
    Simulation, Hochrechnung und die Sätze dazu."""
    laufend = simulation.laufende(con)  # zuerst, damit abgelaufene im Verlauf schon beendet sind
    bereiche = []
    for z in con.execute("SELECT bereich, COUNT(DISTINCT pruefung_id) AS pruefungen FROM v_teilaufgabe "
                         "GROUP BY bereich ORDER BY bereich").fetchall():
        dauer, aufgaben = simulation.aufbau(con, z["bereich"])
        bereiche.append(dict(z) | {"dauer": dauer, "aufgaben": aufgaben, "etikett": "Prüfungsbereich",
                                   "eckdaten": f"{dauer} Minuten · {_anzahl(aufgaben, 'Aufgabe', 'Aufgaben')} · "
                                               f"aus {_anzahl(z['pruefungen'], 'Prüfung', 'Prüfungen')}"})
    verlauf = [dict(s) | {"punkte_100": simulation.umrechnen(s["punkte_erreicht"] or 0, s["punkte_moeglich"] or 0)} | _im_verlauf(s)
               for s in con.execute("SELECT *, strftime('%d.%m.%Y', gestartet_am, 'localtime') AS datum "
                                    "FROM simulation ORDER BY id DESC").fetchall()]
    kandidaten = simulation.schnelltest_kandidaten(con)
    schnelltest = None
    if kandidaten:
        gewaehlt, termine = min(simulation.SCHNELLTEST_ANZAHL, len(kandidaten)), len({k["termin_index"] for k in kandidaten})
        minuten = max(1, round(gewaehlt * sum(k["punkte"] for k in kandidaten) / len(kandidaten)  # im Schnitt der Punkte
                               * simulation.minuten_je_punkt(con, simulation.WISO)))
        schnelltest = {"bereich": simulation.SCHNELLTEST, "etikett": "Schnelltest", "name": "WiSo gemischt",
                       "eckdaten": f"{_anzahl(gewaehlt, 'Teilaufgabe', 'Teilaufgaben')} zum Anklicken · etwa "
                                   f"{_anzahl(minuten, 'Minute', 'Minuten')} · aus {_anzahl(termine, 'Termin', 'Terminen')}",
                       "hinweis": "Zufällig quer durch alle Termine, Zeit wie in der Prüfung. Saku wertet sofort aus."}
    probe = {"anzahl": probepruefung.ANZAHL, "minuten": probepruefung.MINUTEN, "laufend": probepruefung.laufende(con),
             "letzte": con.execute("SELECT punkte, note FROM probepruefung WHERE note IS NOT NULL "
                                   "ORDER BY gestartet_am DESC, id DESC LIMIT 1").fetchone()}
    return {
        "bereiche": bereiche, "verlauf": verlauf, "laufend": laufend, "schnelltest": schnelltest, "probe": probe,
        "hochrechnung": hochrechnung_stand(con),
        "leer": Markup("Noch ist der Garten leer. Lege deine Prüfungen in <code>data/pdfs</code> und starte die Analyse."),
        "motto": "Viel Erfolg. Die Zeit läuft, sobald du startest.",  # davor steht 頑張って
        "laeuft_noch": laufend and f"Eine Simulation läuft noch: {laufend['bereich']}.",
        "gesperrt": "Es läuft schon eine Simulation",
        "erklaerung": "Saku stellt aus Aufgaben verschiedener Jahrgänge eine Prüfung zusammen, die es so nie gab. Bevorzugt kommt, "
                      "was noch nicht sitzt. Sensei ist währenddessen pausiert, wie im Prüfungsraum.",
        "verlauf_leer": Markup('Noch keine Simulation. Zwei bestandene in Folge gehören zur vollen Blüte, <span lang="ja">満開</span>.'),
    }


def starten(con, bereich: str) -> int:
    """Die laufende Simulation, sonst eine neue im Bereich oder der WiSo-Schnelltest; ValueError, wenn der Bereich nichts hergibt."""
    if laufend := simulation.laufende(con):
        return laufend["id"]
    return simulation.schnelltest(con) if bereich == simulation.SCHNELLTEST else simulation.zusammenstellen(con, bereich)


def restzeit(con, sim_id: int) -> int:
    """Sekunden bis zum Ende der Prüfungszeit, nie unter null."""
    return max(0, con.execute(
        "SELECT CAST((julianday(gestartet_am, '+' || dauer_min || ' minutes') - julianday('now')) * 86400 AS INTEGER) "
        "FROM simulation WHERE id = ?", (sim_id,)).fetchone()[0])


def heft(con, sim) -> dict:
    """Die laufende Simulation als Aufgabenheft: Deckblatt mit Eckdaten und Hinweisen, je Aufgabe ihre Teilaufgaben (teile),
    Punkte, Zeitplan und Herkunft."""
    gruppen = [list(g) for _, g in groupby(teilaufgaben(con, sim["id"]), key=lambda t: t["aufgabe_id"])]
    summen = [sum(t["punkte"] or 0 for t in gruppe) for gruppe in gruppen]
    gesamt = sum(summen)
    minuten_je_punkt = sim["dauer_min"] / (gesamt or 1)
    if sim["bereich"] == simulation.SCHNELLTEST:
        wer_prueft = "Alles hier prüft Saku bei der Abgabe selbst, du bekommst sofort Punkte und Note."
    else:
        wer_prueft = ("Ankreuz-, Zuordnungs- und Rechenaufgaben und SQL mit Beispieldaten prüft Saku nach der Abgabe selbst, "
                      "den Rest bewertest du, auf Wunsch mit Sensei.")
    return {
        "rest": restzeit(con, sim["id"]),
        "daten": f"{len(gruppen)} Aufgaben · {sim['dauer_min']} Minuten Prüfungszeit · {komma(gesamt)} Punkte",
        "hinweise": [f"Lies jede Aufgabe ganz, bevor du anfängst. Plane etwa {f'{minuten_je_punkt:.1f}'.replace('.', ',')} Minuten je Punkt.",
                     "Beachte die Operatoren: „nennen“ verlangt Stichworte, „erläutern“ eine Begründung.",
                     f"Deine Antworten werden laufend gespeichert. {wer_prueft}"],
        "aufgaben": [{"titel": f"{nr}. Aufgabe ({komma(summe)} Punkte)", "zeit": f"≈ {int(round(summe * minuten_je_punkt))} min",
                      "herkunft": f"aus {gruppe[0]['termin']}, Aufgabe {gruppe[0]['aufgabe_nr']}", "teile": gruppe}
                     for nr, (gruppe, summe) in enumerate(zip(gruppen, summen), start=1)],
    }


def abschliessen(con, sim) -> None:
    """Abgabe: die Simulation endet; der Schnelltest (nur Anklickbares) wird gleich ausgewertet."""
    con.execute("UPDATE simulation SET beendet_am = COALESCE(beendet_am, datetime('now')) WHERE id = ?", (sim["id"],))
    con.commit()
    if sim["bereich"] == simulation.SCHNELLTEST and sim["note"] is None:  # nur Anklickbares: Saku wertet gleich selbst aus
        simulation.auswerten(con, sim["id"], {t["id"]: t["auto"]["punkte"] for t in mit_vorschlag(con, sim["id"]) if t["auto"]})


def punkte_lesen(paare) -> dict[int, float]:
    """Vergebene Punkte je Teilaufgabe aus (id, Text): Komma oder Punkt, leer zählt null; ValueError bei allem anderen."""
    punkte = {}
    for t_id, wert in paare:
        punkte[t_id] = zahl = float((wert or "0").replace(",", "."))
        if not math.isfinite(zahl):  # „nan“ nimmt float() an, die Note bräche dann ab
            raise ValueError
    return punkte


def erklaerung(teile: list[dict]) -> dict:
    """Was über einer abgegebenen, noch nicht ausgewerteten Simulation steht; auto nur, wenn Saku etwas selbst bewertet hat."""
    return {"abgegeben": "Abgegeben. Vergleiche jede Antwort mit dem Lösungshinweis und vergib dir die Punkte selbst.",
            "sensei": "Sensei kann einen Vorschlag machen, entscheiden tust du.",
            "auto": "Anklickbare Teilaufgaben und SQL mit Beispieldaten hat Saku schon automatisch bewertet; du kannst die Punkte "
                    "noch ändern." if any(t["auto"] for t in teile) else None}


def ergebnis(con, sim) -> dict | None:
    """Was über einer ausgewerteten Simulation steht: der Satz zum Stempel, Punkte und Note, nicht bestanden der Weg in den
    Fehlerkorb. None, solange die Auswertung offen ist."""
    if sim["note"] is None:
        return None
    punkte_100, note = simulation.umrechnen(sim["punkte_erreicht"] or 0, sim["punkte_moeglich"] or 0), simulation.NOTEN[sim["note"]]
    kosten = simulation.kosten(con, sim["id"])
    return {
        "bestanden": bool(sim["bestanden"]),
        "satz": f"Bestanden mit {punkte_100} Punkten, {note}." if sim["bestanden"]
                else "Noch nicht." + (f" Die meisten Punkte kosteten: {', '.join(kosten)}." if kosten else ""),
        "punkte": f"{komma(sim['punkte_erreicht'])} von {komma(sim['punkte_moeglich'])} Punkten · umgerechnet {punkte_100} von 100 "
                  f"· Note {sim['note']} · {note}",
        "hinweis": "Die Hochrechnung ist eine Lernhilfe. Die echten Bestehensregeln der Abschlussprüfung sind komplexer.",
        "fehlerkorb": None if sim["bestanden"] else url_for("keiko.index", modus="fehler"),
    }


@bp.get("/")
def index():
    return render_template("shiken/index.html", **uebersicht(db()))


@bp.post("/neu")
def neu():
    try:
        sim_id = starten(db(), request.form.get("bereich", ""))
    except ValueError:
        abort(400)
    return redirect(url_for("shiken.simulation", sim_id=sim_id))


@bp.get("/<int:sim_id>", endpoint="simulation")
def ansehen(sim_id):
    con = db()
    sim = simulation_oder_404(con, sim_id)
    if sim["beendet_am"]:
        return redirect(url_for("shiken.auswertung", sim_id=sim_id))
    return render_template("shiken/simulation.html", sim=sim, heft=heft(con, sim))


@bp.post("/<int:sim_id>/speichern")
def speichern(sim_id):
    con = db()
    antworten_speichern(con, simulation_oder_404(con, sim_id), _antworten_aus_formular())
    return gespeichert()


@bp.post("/<int:sim_id>/abgeben")
def abgeben(sim_id):
    con = db()
    sim = simulation_oder_404(con, sim_id)
    antworten_speichern(con, sim, _antworten_aus_formular())
    abschliessen(con, sim)
    return redirect(url_for("shiken.auswertung", sim_id=sim_id))


@bp.route("/<int:sim_id>/auswertung", methods=["GET", "POST"])
def auswertung(sim_id):
    con = db()
    sim = simulation_oder_404(con, sim_id)
    if not sim["beendet_am"]:
        return redirect(url_for("shiken.simulation", sim_id=sim_id))
    if request.method == "POST":
        if sim["note"] is None:  # nur einmal auswerten, sonst zählten die Bewertungen doppelt
            try:
                punkte = punkte_lesen((int(name[7:]), wert) for name, wert in request.form.items()
                                      if name.startswith("punkte-") and name[7:].isdigit())
            except ValueError:
                abort(400)
            simulation.auswerten(con, sim_id, punkte)
        return redirect(url_for("shiken.auswertung", sim_id=sim_id))

    teile = mit_vorschlag(con, sim_id)
    return render_template("shiken/auswertung.html", sim=sim, teilaufgaben=teile, ergebnis=ergebnis(con, sim), erklaerung=erklaerung(teile))


# --- Fachgespräch: Projektdokumentation hochladen, Sensei fragt wie ein Prüfer ----------------------------------

def _projekt_ordner():
    return current_app.config["DATEN"] / "projekt"


@bp.get("/fachgespraech")
def fachgespraech():
    from saku.web.routen.sensei import projekt_text
    text = projekt_text()
    name = (_projekt_ordner() / "name.txt").read_text(encoding="utf-8") if (_projekt_ordner() / "name.txt").exists() else ""
    return render_template("shiken/fachgespraech.html", projekt=text, projekt_name=name,
                           woerter=len(text.split()), gespraech=uuid.uuid4().hex)


@bp.post("/fachgespraech/projekt")
def projekt_hochladen():
    """PDF, Markdown oder Text bis 20 MB; gespeichert wird nur der Text (lokal in data/projekt, nie im Repo)."""
    datei = request.files.get("datei")
    if not datei or not datei.filename:
        abort(400)
    roh = datei.read(20 * 1024 * 1024 + 1)
    if len(roh) > 20 * 1024 * 1024:
        abort(413)
    if datei.filename.lower().endswith(".pdf"):
        try:
            with pymupdf.open(stream=roh, filetype="pdf") as doc:
                text = "\n\n".join(seite.get_text() for seite in doc)
        except (RuntimeError, ValueError):
            abort(400)
    elif datei.filename.lower().endswith((".md", ".txt")):
        text = roh.decode("utf-8", errors="replace")
    else:
        abort(400)
    if not text.strip():
        abort(400)  # z. B. ein gescanntes PDF ohne Textebene
    ordner = _projekt_ordner()
    ordner.mkdir(parents=True, exist_ok=True)
    (ordner / "text.md").write_text(text, encoding="utf-8")
    (ordner / "name.txt").write_text(Path(datei.filename).name, encoding="utf-8")
    return redirect(url_for("shiken.fachgespraech"))


@bp.post("/fachgespraech/projekt/entfernen")
def projekt_entfernen():
    for name in ("text.md", "name.txt"):
        (_projekt_ordner() / name).unlink(missing_ok=True)
    return redirect(url_for("shiken.fachgespraech"))
