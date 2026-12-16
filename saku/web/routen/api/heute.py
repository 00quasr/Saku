"""Heute und Fahrplan für die App: dieselben Werte wie die Seiten (routen/heute.py), die Sätze fertig formuliert."""

from flask import Blueprint, abort, request, url_for
from markupsafe import Markup

from saku.lernen import fahrplan, tagesziel
from saku.web import db
from saku.web.routen import heute as seite

bp = Blueprint("heute", __name__)


def _ueben(thema_id: int) -> str:
    return url_for("keiko.index", thema=thema_id)


def _rueckblick(w: dict | None) -> dict | None:
    """Wochenrückblick wie heute/_woche.html, die Zahlen als Text."""
    r = seite.wochenrueckblick(w)
    return r and r | {"zahlen": [{"zahl": str(z["zahl"]), "text": z["text"], "zusatz": z["zusatz"] and Markup(z["zusatz"]).striptags()}
                                 for z in r["zahlen"]]}


def _heute(con) -> dict:
    """Die Seite Heute (heute/index.html) als Daten; ohne „Neu in Saku“ und den Lernkalender der 20 Wochen. Die Sätze
    formuliert seite.uebersicht für beide."""
    u = seite.uebersicht(con)
    tage, station, rechnen, (gerechnet, _) = u["tage"], u["station"], u["rechnen"], u["gerechnet"]
    return {
        "leer": seite.leer(con),
        "gruss": u["gruss"][1],
        "gruss_japanisch": u["gruss"][0],
        "datum": u["datum"],
        "satz": u["satz"],
        "weiter": u["weiter"],
        "knoepfe": u["knoepfe"],
        "termin": {"tage": tage, "text": u["termin_text"], "datum": u["termin_lang"] or None,
                   "vorschlaege": tagesziel.ihk_termine(seite.pruefungsteil(con)) if tage is None else []},
        "ziel": u["ziel"] | {"fehlerkorb": u["rot"], "minuten": u["minuten"]},
        "rechnen": rechnen and {"text": rechnen["satz"].striptags(), "pfad": rechnen["pfad"], "gerechnet": gerechnet, "ziel": u["rechnen_ziel"]},
        "reife": {"prozent": u["prozent"], "mankai": u["mankai"], "satz": u["reife_satz"]}
        | {status: u["reife"][status] or 0 for status in ("gruen", "gelb", "rot", "neu")},
        "station": station and {
            "position": station["position"], "anzahl": len(u["stationen"]), "titel": station["titel"], "text": u["station_text"],
            "pfad": url_for("michi.station", station_id=station["id"]),
            "steine": ["fertig" if s["bestanden"] else "aktuell" if s["aktuell"] else "offen" for s in u["steine"]]},
        "lernserie": {"tage": u["lernserie"], "text": u["lernserie_satz"].striptags(), "woche": [
            {"buchstabe": t["buchstabe"], "uebungen": t["n"], "text": t["text"]} for t in u["woche"]]},
        "themen": [{"name": t["name"], "punkte": t["punkte_gesamt"], "gruen": t["punkte_gruen"], "gelb": t["punkte_gelb"],
                    "rot": t["punkte_rot"], "pfad": _ueben(t["thema_id"])} for t in u["themen"]],
        "luecken": [{"operator": l["operator"], "thema": l["name"], "anzahl": l["n"], "beispiel": l["beispiel"],
                     "pfad": _ueben(l["thema_id"])} for l in u["luecken"]],
        "rueckblick": _rueckblick(u["rueckblick"]),
        "simulation": u["laufend"] and url_for("shiken.simulation", sim_id=u["laufend"]["id"]),
    }


@bp.get("/heute")
def heute():
    return _heute(db())


@bp.post("/heute/termin")
def termin():
    """Prüfungstermin des gewählten Teils eintragen, {"datum": "JJJJ-MM-TT"}; zurück kommt Heute mit dem neuen Tagesziel."""
    con = db()
    rumpf = request.get_json(silent=True)
    try:
        seite.termin_setzen(con, str(rumpf.get("datum", "")).strip() if isinstance(rumpf, dict) else "")
    except ValueError:
        abort(400, "Das ist kein gültiges Datum.")
    return _heute(con)


def _anteile(a: dict) -> dict:
    return {"sicher": a["sicher"], "aufbau": a["aufbau"], "nie": a["nie"], "text": a["text"]}


@bp.get("/fahrplan")
def fahrplan_bis_zur_pruefung():
    """Die Seite Fahrplan (heute/fahrplan.html) als Daten, ?tage=30 für die längere Prognose; statt der Kalenderdatei die
    Meilensteine als Liste. Die Sätze formuliert seite.fahrplan_werte für beide; leer: noch keine Teilaufgaben, wie auf Heute."""
    con = db()
    w = seite.fahrplan_werte(con, 30 if request.args.get("tage") == "30" else 14)
    tempo, gesamt = w["tempo"], w["abdeckung"]["gesamt"]
    return {
        "leer": seite.leer(con),
        "titel": w["titel"],
        "kennzahlen": [k | {"zahl": str(k["zahl"])} for k in w["kennzahlen"]],
        "hinweis": w["hinweis"],
        "spanne": w["spanne"],
        "prognose": [{
            "tag": t["tag"].isoformat(), "buchstabe": t["buchstabe"], "nummer": t["tag"].day,
            "wdh": t["wdh"], "neu": t["neu"], "heute": t["heute"], "pruefung": t["pruefung"], "text": t["vorgelesen"]} for t in w["prognose"]],
        "tempo": tempo | {"titel": Markup(tempo["titel"]).striptags(), "hinweis": tempo["hinweis"] and tempo["hinweis"].striptags()},
        "abdeckung": _anteile(gesamt) | {
            "satz": gesamt["satz"].striptags(),
            "bereiche": [_anteile(b) | {"name": b["name"], "themen": [
                _anteile(th) | {"name": th["name"], "pfad": _ueben(th["id"])} for th in b["themen"]]} for b in w["abdeckung"]["bereiche"]]},
        "gewinn": [{"name": th["name"], "punkte": th["punkte"], "pfad": _ueben(th["thema_id"]), "text": th["text"]} for th in w["gewinn"]],
        "meilensteine": [{"uid": m["uid"], "datum": f"{m['tag']:%d.%m.%Y}", "titel": m["titel"].removeprefix("Saku: "), "text": m["text"]}
                         for m in fahrplan.meilensteine(con)],
    }
