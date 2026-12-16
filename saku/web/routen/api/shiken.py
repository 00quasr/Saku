"""Prüfung (Shiken 試験) für die App (docs/API.md): Übersicht mit Hochrechnung, Simulation und WiSo-Schnelltest, Auswertung.
Zusammengestellt, gespeichert, ausgewertet und formuliert wird in saku/web/routen/shiken.py und saku/lernen, hier entsteht
nur das JSON; reicher Inhalt kommt aus den Makros der Web-Oberfläche."""

import json

from flask import Blueprint, abort, get_template_attribute, request

from saku.lernen import antwort, simulation
from saku.web import db
from saku.web.routen import shiken as web
from saku.web.routen.api import baustein
from saku.web.routen.api.keiko import BAUSTEINE, eingabe, eingabefeld, marken, teilaufgabe

bp = Blueprint("shiken", __name__, url_prefix="/shiken")


def _rumpf() -> dict:
    daten = request.get_json(silent=True)
    return daten if isinstance(daten, dict) else {}


def _liste(wert) -> list[dict]:
    return [x for x in wert if isinstance(x, dict)] if isinstance(wert, list) else []


def _zeit(zeitpunkt: str) -> str:
    """SQLite schreibt UTC ohne Zone; die App bekommt ISO 8601."""
    return zeitpunkt.replace(" ", "T") + "Z"


# --- Simulation und Auswertung als JSON ---

def _teil(t: dict) -> dict:
    """Teilaufgabe und was schon eingegeben ist, in der Gestalt, in der die App es schickt (AntwortWert). Anklickbar ist wie
    im Heft der Web-Oberfläche nur, was Saku auch prüft; sonst bleibt es Text und die Optionen stehen in der Aufgabe."""
    daten, e = teilaufgabe(t), t["eingabe"] or {}
    if t["eingabe"] is None and daten["antwort"]["art"] in antwort.AUTOMATISCH:
        daten |= {"antwort": eingabefeld(t | {"antwort": None}), "aufgabe_html": baustein(BAUSTEINE, "aufgabe", t)}
    feld = daten["antwort"]
    return {"teilaufgabe": daten, "eingabe": {
        "wahl": e.get("wahl", []), "zahl": e.get("zahl", ""),
        "position": [{"wert": wert, "platz": platz} for wert, platz in e.get("position", {}).items() if platz],
        "ziel": [{"wert": wert, "ziel": ziel} for wert, ziel in e.get("ziel", {}).items() if ziel],
        # Code und SQL beginnen mit der Vorlage, wie AntwortWert(fuer:) in der App
        "text": "" if t["eingabe"] is not None else t["eigene"] or (feld["vorlage"] if feld["art"] in ("code", "sql") else "")}}


def _heft(con, sim) -> dict:
    """Die laufende Simulation: rest in Sekunden zählt (die Uhr des Servers), der Kontext steht einmal je Aufgabe."""
    h = web.heft(con, sim)

    def teil(t: dict) -> dict:
        daten = _teil(t) | {"kennung": f"{t['kennung']})"}
        daten["teilaufgabe"]["kontext_html"] = None
        return daten
    return {
        "gestartet_am": _zeit(sim["gestartet_am"]), "dauer_min": sim["dauer_min"], "rest": h["rest"],
        "daten": h["daten"], "hinweise": h["hinweise"],
        "aufgaben": [{"titel": a["titel"], "zeit": a["zeit"], "herkunft": a["herkunft"],
                      "kontext_html": baustein(BAUSTEINE, "kontext", a["teile"][0]),
                      "teilaufgaben": [teil(t) for t in a["teile"]]} for a in h["aufgaben"]],
    }


def _bewertung(t: dict, fertig: bool) -> dict:
    """Zeile der Auswertung: die eigene Antwort (anklickbar mit Marken, sonst als Text), der Lösungshinweis und die Punkte;
    vor dem Auswerten der Vorschlag von Saku (vorbelegt) oder der Stichpunkt-Abgleich, danach was vergeben wurde."""
    auto, offen = t["auto"], not fertig
    anklickbar = bool(auto) and auto["werte"] is not None
    return _teil(t) | {
        "marken": marken(t["antwort"], t["eingabe"], auto["werte"]) if anklickbar else None,
        "eigene": None if anklickbar else t["eigene"],
        "loesung_html": baustein(BAUSTEINE, "loesung", t),
        "von": t["von"], "erreicht": t["erreicht_text"] if fertig else None, "bewertet": t["bewertet"] if fertig else None,
        "vorbelegt": web.komma(auto["punkte"]) if offen and auto else None,
        "auto": {"text": get_template_attribute(BAUSTEINE, "auto_hinweis")(auto, "").striptags(), "fehler": auto["fehler"]}
        if offen and auto else None,
        "stichpunkte_html": baustein("keiko/_stichpunkte.html", "kompakt", t["stichpunkte"], f"stichpunkte-{t['id']}")
        if offen and t["stichpunkte"] else None,
    }


def _auswertung(con, sim) -> dict:
    fertig, teile = sim["note"] is not None, web.mit_vorschlag(con, sim["id"])
    e = web.erklaerung(teile)
    return {
        "fertig": fertig, "ergebnis": web.ergebnis(con, sim),
        # ohne den Satz zu Sensei: den Punktevorschlag gibt es in der App noch nicht
        "erklaerung": None if fertig else " ".join(filter(None, (e["abgegeben"], e["auto"]))),
        "teilaufgaben": [_bewertung(t, fertig) for t in teile],
    }


def _stand(con, sim_id: int) -> dict:
    """Die Simulation, wie sie gerade steht: läuft sie, das Heft (simulation), sonst die Auswertung. Die Web-Oberfläche
    leitet dafür zwischen ihren beiden Seiten um."""
    sim = web.simulation_oder_404(con, sim_id)
    beendet = bool(sim["beendet_am"])
    return {"id": sim["id"], "bereich": sim["bereich"], "simulation": None if beendet else _heft(con, sim),
            "auswertung": _auswertung(con, sim) if beendet else None}


def _antworten(con, sim_id: int) -> list[tuple[int, str | None]]:
    """Die Antworten der App ({antworten: [{teilaufgabe_id, eingabe}]}), wie das Formular der Web-Oberfläche sie speichert:
    Anklickbares als JSON (antwort.eingabe), alles andere als Text; leer oder nur die Vorlage heißt keine Antwort."""
    teile, werte = {t["id"]: t for t in web.teilaufgaben(con, sim_id)}, []
    for a in _liste(_rumpf().get("antworten")):
        t = teile.get(a.get("teilaufgabe_id")) if type(a.get("teilaufgabe_id")) is int else None
        if t is None:
            continue
        e = eingabe(a.get("eingabe"))
        text = e.pop("text")
        if t["eingabe"] is not None:
            werte.append((t["id"], json.dumps(e)))
        else:
            vorlage = (t["antwort"] or {}).get("vorlage") or ""
            werte.append((t["id"], None if text.strip() in ("", vorlage.strip()) else text))
    return werte


# --- Routen ---

@bp.get("")
def uebersicht():
    """Wählbare Prüfungsbereiche (zuletzt der WiSo-Schnelltest, wenn es ihn gibt), laufende Simulation, Hochrechnung und
    Verlauf. leer: der Satz, wenn noch keine Prüfungen im Katalog sind."""
    u = web.uebersicht(db())
    h, laufend = u["hochrechnung"], u["laufend"]
    return {
        "leer": None if u["bereiche"] else u["leer"].striptags(),
        "motto": u["motto"], "erklaerung": u["erklaerung"],
        "laufend": laufend and {"id": laufend["id"], "hinweis": u["laeuft_noch"], "gesperrt": u["gesperrt"]},
        "bereiche": [{"bereich": b["bereich"], "etikett": b["etikett"], "name": b.get("name", b["bereich"]),
                      "eckdaten": b["eckdaten"], "hinweis": b.get("hinweis")}
                     for b in u["bereiche"] + ([u["schnelltest"]] if u["schnelltest"] else [])],
        "hochrechnung": {
            "erklaerung": h["erklaerung"], "punkte": h["punkte"], "note": h["note_text"], "bestanden": h["bestanden"], "urteil": h["urteil"],
            # eigene Punkte speichert POST /api/einstellungen/<einstellung>
            "zeilen": [{"einstellung": f"note_{z['schluessel']}", "name": z["name"], "gewicht": z["gewicht_text"], "punkte": z["punkte"],
                        "eigene_punkte": z["eigene_punkte"], "quelle": z["quelle_text"], "note": z["note"]} for z in h["zeilen"]],
            "regeln": [{"text": text, "erfuellt": erfuellt} for text, erfuellt in h["regeln"]],
            "ergaenzungen": h["ergaenzungen"],
        },
        "verlauf": [{"id": s["id"], "gestartet_am": _zeit(s["gestartet_am"]), "datum": s["datum"], "bereich": s["bereich"],
                     "stand": s["stand"], "punkte": s["punkte_100"] if s["stand"] == "fertig" else None, "note": s.get("note_text"),
                     "bestanden": bool(s["bestanden"]) if s["stand"] == "fertig" else None, "ergebnis": s["ergebnis"]}
                    for s in u["verlauf"]],
        "verlauf_leer": u["verlauf_leer"].striptags(),
    }


@bp.post("/neu")
def neu():
    """{"bereich": …} aus der Übersicht: die laufende Simulation oder eine neue, wie /shiken/neu."""
    con = db()
    try:
        return _stand(con, web.starten(con, str(_rumpf().get("bereich") or "")))
    except ValueError:
        abort(400, "In diesem Prüfungsbereich gibt es keine Aufgaben.")


@bp.get("/<int:sim_id>")
@bp.get("/<int:sim_id>/auswertung")
def stand(sim_id):
    return _stand(db(), sim_id)


@bp.post("/<int:sim_id>/speichern")
def speichern(sim_id):
    """Antworten zwischenspeichern; rest stellt die Uhr der App nach (0: die Zeit ist um, die App gibt ab)."""
    con = db()
    sim = web.simulation_oder_404(con, sim_id)
    web.antworten_speichern(con, sim, _antworten(con, sim_id))
    return {"meldung": web.gespeichert(), "rest": 0 if sim["beendet_am"] else web.restzeit(con, sim_id)}


@bp.post("/<int:sim_id>/abgeben")
def abgeben(sim_id):
    """Letzte Antworten speichern und abgeben, auch kurz nach Ablauf der Zeit; der Schnelltest ist danach gleich ausgewertet."""
    con = db()
    sim = web.simulation_oder_404(con, sim_id)
    web.antworten_speichern(con, sim, _antworten(con, sim_id))
    web.abschliessen(con, sim)
    return _stand(con, sim_id)


@bp.post("/<int:sim_id>/auswertung")
def auswerten(sim_id):
    """{punkte: [{teilaufgabe_id, punkte}]}, Punkte als Zahl oder Text („2,5“). Nur einmal: ist schon ausgewertet (oder läuft
    die Simulation noch), ändert sich nichts und es kommt der Stand zurück."""
    con = db()
    sim = web.simulation_oder_404(con, sim_id)
    if sim["beendet_am"] and sim["note"] is None:
        paare = [(p.get("teilaufgabe_id"), p.get("punkte")) for p in _liste(_rumpf().get("punkte"))]
        try:
            if any(type(t_id) is not int or type(wert) not in (str, int, float) for t_id, wert in paare):
                raise ValueError
            punkte = web.punkte_lesen((t_id, str(wert)) for t_id, wert in paare)
        except ValueError:
            abort(400, "Punkte sind Zahlen, zum Beispiel 4 oder 2,5.")
        simulation.auswerten(con, sim_id, punkte)
    return _stand(con, sim_id)
