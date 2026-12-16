"""Lernpfad (Michi) für die App: der Pfad, die Station und ihr Mini-Test. Gerechnet und formuliert wird in
saku/web/routen/michi.py und saku/lernen/pfad.py, hier entsteht nur das JSON."""

import json

from flask import Blueprint, abort, get_template_attribute, request, url_for
from markupsafe import Markup

from saku.db import einstellung, setze_einstellung
from saku.lernen import karten, pfad
from saku.web import db
from saku.web.routen import api
from saku.web.routen import michi as web
from saku.web.routen.api.keiko import BAUSTEINE, eingabe, marken, teilaufgabe

bp = Blueprint("michi", __name__, url_prefix="/michi")

# einstellung: {"<station>": [Teilaufgaben des Mini-Tests, den die App dort geöffnet hat]}
MERKER = "michi_test"
EINMAL = "Jeder Mini-Test wird nur einmal ausgewertet. Für einen weiteren Versuch startest du einen neuen."


def _station(s: dict) -> dict:
    """Eine Station (web.stationen): ihr Stand zum Unterscheiden und als Wort, die Wachstumsstufe mit Zeichen und Wort."""
    zeichen, wort = pfad.STUFEN[s["stufe"]]
    return {"id": s["id"], "position": s["position"], "titel": s["titel"], "ort": s["ort"],
            "stand": s["stand"], "stand_text": s["stand_text"], "fortschritt": s["fortschritt"],
            "stufe": s["stufe"], "stufe_zeichen": zeichen, "stufe_wort": wort}


def _frei(con, station_id: int) -> dict:
    """Die Station, wenn ihr Mini-Test offensteht. Die Web-Oberfläche leitet sonst zur Station um, die App bekommt den Satz."""
    s, liste = web.station_oder_404(con, station_id)
    if s["gesperrt"]:
        abort(400, web.gesperrt_hinweis(s, liste).striptags())
    return s


# --- Der laufende Mini-Test: Die App lädt neu, wenn man zum Bereich zurückkommt, und braucht dann dieselben Teilaufgaben ---

def _gemerkt(con) -> dict:
    return json.loads(einstellung(con, MERKER, "{}"))


def _merken(con, station_id: int, ids: list[int]) -> None:
    """Teilaufgaben des geöffneten Mini-Tests festhalten; leer: er ist ausgewertet."""
    gemerkt = _gemerkt(con) | {str(station_id): ids}
    setze_einstellung(con, MERKER, json.dumps({s: i for s, i in gemerkt.items() if i}))


def _laufend(con, station_id: int) -> list[int]:
    """Teilaufgaben des Mini-Tests, der geöffnet und noch nicht ausgewertet ist; sonst nichts. Nur was noch zur Station
    gehört: nach einem Lauf der Analyse können die Nummern anderes meinen."""
    offen = con.execute("SELECT 1 FROM stationstest WHERE station_id = ? AND beendet_am IS NULL AND punkte_moeglich IS NULL",
                        (station_id,)).fetchone()
    gehoert = set(pfad.teilaufgaben(con, station_id)) if offen else ()
    return [t_id for t_id in _gemerkt(con).get(str(station_id), []) if t_id in gehoert]


# --- Routen ---

@bp.get("")
def index():
    """Der Lernpfad: alle Stationen in ihrer Reihenfolge; ohne Stationen der Satz, warum es noch keinen Pfad gibt."""
    k = web.pfad_kontext(db())
    return {"stand": k["stand"], "leer": k["leer"] and k["leer"].striptags(), "stationen": [_station(s) for s in k["stationen"]]}


@bp.get("/<int:station_id>")
def station(station_id):
    """Die Station wie /michi/<station>: Einführung, Themen, der Sprung nach Üben, Rechentraining und der Stand des Mini-Tests."""
    con = db()
    k = web.station_kontext(con, station_id)
    s, hinweis = k["station"], k["gesperrt_hinweis"]
    themen = con.execute(f"SELECT id, name FROM thema WHERE id IN ({','.join('?' * len(s['themen']))}) ORDER BY ebene, position",
                         s["themen"])
    return {
        "station": _station(s), "gesperrt_hinweis": hinweis and hinweis.striptags(),
        "einfuehrung_html": api.prosa(k["einfuehrung"], quellen=True)
        or api.dokument(Markup('<p class="gedaempft">%s</p>') % web.SATZ["ohne_einfuehrung"]),
        "themen": [{"id": t["id"], "name": t["name"], "ziel": url_for("niwa.index", thema=t["id"])} for t in themen],
        "ueben": k["ueben"],
        "rechentraining": [{"titel": r["art"].titel, "stand": r["stand"].striptags(), "ziel": url_for("rechnen.aufgabe", art=r["art"].slug)}
                           for r in k["rechentraining"]],
        "mini_test": {"text": k["test_satz"], "zuletzt": k["zuletzt"], "hinweis": EINMAL,
                      "offen": not s["gesperrt"], "laeuft": bool(_laufend(con, station_id))},
    }


def _aufgabe(t: dict) -> dict:
    """Teilaufgabe im Mini-Test: wie sie zu Punkten kommt (web.testart) und der Satz dazu. Die Lösung steht dabei, wo man
    sie selbst aufdeckt; wo Saku prüft, kommt sie erst mit dem Prüfen."""
    art = web.testart(t)
    return {"teilaufgabe": teilaufgabe(t), "art": art,
            "hinweis": {"pruefen": web.SATZ["ohne_pruefen"], "vergleichen": web.SATZ["nur_abgleich"]}.get(art),
            "loesung_html": None if art == "pruefen" else api.baustein(BAUSTEINE, "loesung", t)}


@bp.get("/<int:station_id>/test")
def test(station_id):
    """Der Mini-Test der Station. Wie die Seite im Web öffnet der Aufruf einen; läuft aber schon einer (geöffnet, nicht
    ausgewertet), kommt der mit denselben Teilaufgaben wieder, statt ihn durch einen neuen zu ersetzen."""
    con = db()
    s = _frei(con, station_id)
    aufgaben = karten.lade(con, _laufend(con, station_id))
    if not aufgaben:
        aufgaben = web.test_oeffnen(con, station_id)
        _merken(con, station_id, [t["id"] for t in aufgaben])
    return {"station": _station(s), "anleitung": web.SATZ["anleitung"], "leer": None if aufgaben else web.SATZ["ohne_aufgaben"],
            "aufgaben": [_aufgabe(t) for t in aufgaben]}


def _rumpf() -> dict:
    daten = request.get_json(silent=True)
    return daten if isinstance(daten, dict) else {}


@bp.post("/<int:station_id>/test/<int:t_id>/pruefen")
def test_pruefen(station_id, t_id):
    """{"eingabe": AntwortWert} prüfen wie im Web. Anklickbar oder SQL mit Sandbox: vorbelegte Punkte, die änderbar bleiben,
    Marken je Option und die Lösung. Freitext: Lösung und Stichpunkt-Abgleich als Hinweis, punkte bleibt null."""
    con = db()
    web.station_oder_404(con, station_id)
    t = next(iter(karten.lade(con, [t_id])), None) or abort(404)
    e = eingabe(_rumpf().get("eingabe"))
    p = web.pruefung(con, t, e, e["text"])
    v, abgleich = p["v"], p["hinweis"]
    return {
        "punkte": v and v["punkte"], "fehler": bool(v and v["fehler"]),
        "hinweis": v and get_template_attribute(BAUSTEINE, "auto_hinweis")(v, "").striptags(),
        "marken": marken(t["antwort"], e, v["werte"]) if v and v["werte"] is not None else None,
        "loesung_html": api.baustein(BAUSTEINE, "loesung", t),
        "abgleich_html": abgleich and api.baustein("keiko/_stichpunkte.html", "kompakt", abgleich, f"stichpunkte-{t_id}"),
    }


@bp.post("/<int:station_id>/test")
def test_auswerten(station_id):
    """{"antworten": [{"id", "eingabe", "punkte"}]} auswerten wie das Formular im Web: punkte sind die selbst vergebenen oder
    die vorbelegten; ohne (null) wertet Saku die Eingabe selbst aus. Zweimal geschickt zählt einmal: dann das Ergebnis von eben."""
    con = db()
    s = _frei(con, station_id)
    liste = _rumpf().get("antworten")
    antworten = {a["id"]: a for a in (liste if isinstance(liste, list) else []) if isinstance(a, dict) and type(a.get("id")) is int}

    def eigene(t: dict) -> tuple[dict, str]:
        e = eingabe(antworten[t["id"]].get("eingabe"))
        return e, e["text"]
    # als Text wie aus dem Formular: 0 Punkte sind eine Angabe, nur null ist keine
    punkte = web.test_punkte(con, list(antworten), lambda t_id: None if (p := antworten[t_id].get("punkte")) is None else str(p), eigene)
    ergebnis = web.test_ergebnis(con, s, punkte)
    _merken(con, station_id, [])
    return {k: ergebnis[k] for k in ("bestanden", "titel", "punkte", "noetig", "text", "weiter")}
