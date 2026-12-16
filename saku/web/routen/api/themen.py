"""Themen (Niwa) für die App: die Gliederung als Baum statt des Graphen, dazu die Notizen zu Thema, Begriff und Lernfeld.
Die Daten kommen aus denselben Funktionen wie die Web-Oberfläche (saku/niwa.py, routen/niwa.py)."""

from flask import Blueprint, current_app, render_template, url_for
from jinja2.filters import do_truncate
from markupsafe import Markup

from saku import niwa
from saku.sensei.prompts import zahl
from saku.sensei.suche import quellen_links
from saku.web import db, klartext, markdown_zu_html
from saku.web.routen import api
from saku.web.routen import niwa as seite

bp = Blueprint("themen", __name__)

# Reihenfolge des Balkens wie in der Notiz der Web-Oberfläche
STATUS = ("gruen", "gelb", "rot", "neu")


def anzahl(n: int, ein: str, mehrere: str) -> str:
    return f"{n} {ein if n == 1 else mehrere}"


def _sicher(t) -> str:
    return f"{round(100 * t['beherrschung'])} % sicher"


def _stufe(t) -> dict:
    kanji, wort = niwa.STUFEN[t["stufe"]]
    return {"stufe": t["stufe"], "stufe_zeichen": kanji, "stufe_wort": wort}


def _knoten(t, aufgeblueht: bool = False) -> dict:
    """Ein Thema der Gliederung (Zeile aus niwa._im_umfang) mit Wachstumsstufe, Lernstand und Gewicht in der Prüfung."""
    gewicht = (f"{zahl(t['punkte_gesamt'])} Punkte · {zahl(round(t['anteil_prozent'], 1))} % aller Punkte"
               if t["anteil_prozent"] else "Kam in den Prüfungen noch nicht dran.")
    return {"id": t["id"], "name": t["name"], "art": niwa.ART[t["ebene"]], **_stufe(t), "lernstand": _sicher(t),
            "gewicht": gewicht, "aufgeblueht": aufgeblueht, "kinder": []}


def _verweise(zeilen) -> list[dict]:
    return [{"id": z["id"], "name": z["name"]} for z in zeilen]


def _fundstellen(zeilen) -> list[dict]:
    """Teilaufgaben einer Notiz wie in der Web-Oberfläche: Termin, Status, Auszug und der Sprung nach Üben."""
    return [{"teilaufgabe_id": t["teilaufgabe_id"], "titel": f"{t['termin']} · Aufgabe {t['aufgabe_nr']} {t['kennung']}",
             "status": t["status"], "punkte": f"{zahl(t['punkte'] or 0)} P.",
             "auszug": do_truncate(current_app.jinja_env, klartext(t["text"]), 110),
             "ziel": url_for("keiko.index", teilaufgabe=t["teilaufgabe_id"])} for t in zeilen]


@bp.get("/themen")
def themen():
    """Bereiche → Themen → Unterthemen im Umfang und die Lernfelder. Wie beim Öffnen des Gartens im Web gilt ein Thema
    einmal als aufgeblüht, wenn es seit dem letzten Besuch eine Stufe aufgestiegen ist."""
    con = db()
    zeilen = niwa._im_umfang(con)
    bluehend = niwa.aufgeblueht(con, {"knoten": [{"id": f"t{t['id']}", "stufe": t["stufe"]} for t in zeilen]})
    knoten = {t["id"]: _knoten(t, f"t{t['id']}" in bluehend) for t in zeilen}
    for t in zeilen:
        if t["eltern_id"] in knoten:
            knoten[t["eltern_id"]]["kinder"].append(knoten[t["id"]])
    return {
        "bereiche": [knoten[t["id"]] for t in zeilen if t["ebene"] == 1],
        "lernfelder": [{"id": lf["id"], "name": f"LF{lf['nummer']} {lf['titel']}",
                        "untertitel": f"{lf['jahr']}. Jahr · {anzahl(len(lf['themen']), 'Thema', 'Themen')} · "
                                      f"{anzahl(lf['teilaufgaben'], 'Teilaufgabe', 'Teilaufgaben')}"} for lf in niwa.lehrplan(con)],
    }


@bp.get("/themen/<int:thema_id>")
def thema(thema_id):
    """Die Notiz zum Thema wie /niwa/thema/<id>, dazu seine Unterthemen und was darauf aufbaut (im Web zeigt das der Graph)."""
    notiz = seite.thema_notiz(thema_id)
    con, t, rechenart, wissen = db(), notiz["thema"], notiz["rechenart"], notiz["wissen"]
    gesamt = t["punkte_gesamt"] or 1
    return {
        "id": thema_id, "name": t["name"], "art": niwa.ART[t["ebene"]], **_stufe(t),
        "kennzahlen": f"{_sicher(t)} · {zahl(t['punkte_gesamt'])} Punkte in den Prüfungen",
        "lernstand": [{"status": s, "anteil": t[f"punkte_{s}"] / gesamt, "text": f"{zahl(t[f'punkte_{s}'])} Punkte"} for s in STATUS],
        "ueben": url_for("keiko.index", thema=thema_id),
        "rechnen": {"titel": rechenart.titel, "ziel": url_for("rechnen.aufgabe", art=rechenart.slug)} if rechenart else None,
        "beschreibung_html": api.dokument(Markup('<div class="prosa">%s</div>') % quellen_links(con, markdown_zu_html(wissen)))
                             if (wissen or "").strip() else None,
        "lernfelder": [{"id": lf["id"], "name": f"LF{lf['nummer']} {lf['titel']}"} for lf in notiz["lernfelder"]],
        "unterthemen": [_knoten(u) for u in niwa._im_umfang(con) if u["eltern_id"] == thema_id],
        "voraussetzungen": _verweise(notiz["voraussetzungen"]),
        "folgen": _verweise(con.execute("SELECT th.id, th.name FROM thema_voraussetzung tv JOIN thema th ON th.id = tv.thema_id "
                                        "WHERE tv.voraussetzung_id = ? ORDER BY th.name", (thema_id,))),
        "begriffe": _verweise(notiz["begriffe"]),
        "teilaufgaben": _fundstellen(notiz["teilaufgaben"]),
    }


@bp.get("/begriffe/<int:begriff_id>")
def begriff(begriff_id):
    """Die Notiz zum Fachbegriff wie /niwa/begriff/<id>; die Erklärung von Sensei nur, wenn es sie schon gibt."""
    notiz = seite.begriff_notiz(begriff_id)
    b = notiz["begriff"]
    return {
        "id": b["id"], "name": b["name"],
        "kennzahlen": f"{anzahl(len(notiz['fundstellen']), 'Fundstelle', 'Fundstellen')} in den Prüfungen",
        "erklaerung_html": api.dokument(Markup(render_template("niwa/_erklaerung.html", begriff=b))) if b["erklaerung"] else None,
        "themen": _verweise(notiz["themen"]), "verwandt": _verweise(notiz["verwandt"]),
        "fundstellen": _fundstellen(notiz["fundstellen"]),
    }


@bp.get("/lernfelder/<int:lernfeld_id>")
def lernfeld(lernfeld_id):
    """Die Notiz zum Lernfeld wie /niwa/lernfeld/<id>: seine Themen und wie oft sie geprüft wurden."""
    feld = seite.lernfeld_notiz(lernfeld_id)
    stunden = f"{feld['stunden']} Unterrichtsstunden · " if feld["stunden"] else ""
    return {
        "id": feld["id"], "name": feld["titel"], "etikett": f"Lernfeld {feld['nummer']} · {feld['jahr']}. Ausbildungsjahr",
        "kennzahlen": f"{stunden}{anzahl(feld['teilaufgaben'], 'Teilaufgabe', 'Teilaufgaben')} in den Prüfungen",
        "themen": [{"id": t["id"], "name": t["name"],
                    "untertitel": f"{anzahl(t['teilaufgaben'], 'Teilaufgabe', 'Teilaufgaben')} · {anzahl(t['termine'], 'Termin', 'Termine')}"}
                   for t in feld["themen"]],
    }
