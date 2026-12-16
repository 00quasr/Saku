"""Grundwissen (Begriffs-Karten) und Verlauf im Bereich Üben für die App. Gerechnet und formuliert wird in
saku/web/routen/keiko.py (begriff_karte, begriff_bewertung, verlauf_kontext), hier entsteht nur das JSON."""

from flask import Blueprint, request

from saku.web import db
from saku.web.routen import keiko as web
from saku.web.routen.api import prosa
from saku.web.routen.api.heute import _rueckblick
from saku.web.routen.api.keiko import WORTE, ZEICHEN, _liste, _rumpf, _satz, _verweis, _zahl

bp = Blueprint("grundwissen", __name__, url_prefix="/keiko")


def _stand(k: dict) -> dict:
    """Karte oder Abschluss aus keiko.begriff_karte. zustand schickt die App bei jedem Bewerten unverändert zurück, wie
    die Web-Oberfläche ihr verstecktes Feld runde."""
    karte, umgekehrt, eben, abschluss = k["karte"], k["umgekehrt"], k.get("rueckmeldung"), k["abschluss"]
    return {
        "zustand": {"runde": k["runde"]}, "umgekehrt": umgekehrt, "etikett": k["etikett"],
        "rueckmeldung": eben and {"richtig": eben["richtig"], "text": eben["text"]},
        "karte": karte and {
            "id": karte["id"], "status": karte["status"],
            # umgekehrt bleibt der Name verdeckt: Er ist die Antwort
            "name": None if umgekehrt else karte["name"],
            "haeufigkeit": None if umgekehrt else k["haeufigkeit"],
            "definition_html": prosa(k["definition"] if umgekehrt else karte["erklaerung"]),
            "fundstellen": None if umgekehrt else _verweis("Fundstellen unter Themen", "niwa.index", begriff=karte["id"]),
            "frage": k["frage"] if umgekehrt else None,
            "optionen": [{"id": o["id"], "name": o["name"]} for o in k["optionen"]] if umgekehrt and not k["zu_wenig"] else [],
            "hinweis": k["zu_wenig"] if umgekehrt else None,
        },
        "abschluss": abschluss and {
            "titel": abschluss["titel"], "text": abschluss["text"] and abschluss["text"].striptags(),
            "weiter": [_verweis("Zu Heute", "heute.index"), _verweis("Aufgaben üben", "keiko.index")]},
    }


@bp.get("/grundwissen")
def grundwissen():
    """Die nächste Begriffs-Karte oder der Abschluss; ?modus=umgekehrt: die Definition lesen und unter vier Begriffen wählen."""
    return _stand(web.begriff_karte(db(), [], request.args.get("modus") == "umgekehrt"))


@bp.post("/grundwissen/<int:begriff_id>/bewerten")
def bewerten(begriff_id):
    """{"zustand", "ergebnis": 1|2|3} nach dem Aufdecken, oder umgekehrt {"zustand", "wahl": <id>} (richtig → 3, falsch → 1);
    weiter mit der nächsten Karte, umgekehrt samt Rückmeldung."""
    daten = _rumpf()
    zustand = daten.get("zustand")
    runde = web._zahlen(_liste(zustand.get("runde")) if isinstance(zustand, dict) else [])
    return _stand(web.begriff_bewertung(db(), begriff_id, runde, _zahl(daten.get("ergebnis"), ganz=True), _zahl(daten.get("wahl"), ganz=True)))


def _summe(s: dict, ergebnis: dict) -> str:
    """„3 Bewertungen · 2 Teilaufgaben · ✓ 2 · ~ 0 · ✗ 1 · etwa 4 min“, wie die Zeile unter dem Tag in keiko/verlauf.html."""
    return " · ".join([s["umfang"], *(f"{ergebnis[e]} {n}" for e, n in s["ergebnisse"]), *([s["dauer"]] if s["dauer"] else [])])


@bp.get("/verlauf")
def verlauf():
    """Wochenrückblick (nur auf der ersten Seite) und alle Bewertungen nach Tagen, neueste zuerst; ?ergebnis=1|2|3 filtert,
    ?seite= holt ältere. Ein Tag kann über zwei Seiten gehen: gleiche datum gehören zusammen."""
    k = web.verlauf_kontext(db(), request.args.get("ergebnis", type=int), request.args.get("seite", 0, type=int))
    return {
        "rueckblick": _rueckblick(k["rueckblick"]),
        "filter": [{"ergebnis": wert, "titel": text, "zeichen": ZEICHEN.get(wert), "anzahl": n, "gewaehlt": wert == k["ergebnis"]}
                   for wert, text, n in k["nach_ergebnis"]],
        "tage": [{
            "datum": t["datum"], "name": t["name"],
            "summe": _summe(t["summe"], ZEICHEN), "summe_vorlesen": _summe(t["summe"], WORTE),
            "bewertungen": [{
                "uhrzeit": z["uhrzeit"], "kennung": _satz("kennung", z), "bereich": z["bereich"],
                "ergebnis": z["ergebnis"], "zeichen": ZEICHEN[z["ergebnis"]], "wort": WORTE[z["ergebnis"]],
                "punkte": z["punkte_text"], "quelle": k["quellen"][z["quelle"]],
                "pfad": z["pfad"]} for z in t["zeilen"]]} for t in k["tage"]],
        "leer": None if k["tage"] else k["leer"],
        "naechste_seite": k["seite"] + 1 if k["weiter"] else None,
    }
