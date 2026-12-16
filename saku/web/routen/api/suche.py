"""Suche für die App: dieselben Treffer wie die Befehlspalette ⌘K (routen/suche.py), dazu Fachbegriffe. Jeder Treffer nennt
sein Ziel als Web-Pfad; Themen und Begriffe führen in die Notiz statt gleich ins Üben."""

from urllib.parse import urlsplit

from flask import Blueprint, current_app, request, url_for
from jinja2.filters import do_truncate

from saku.web import db, klartext
from saku.web.routen import suche
from saku.web.routen.api.themen import anzahl

bp = Blueprint("suche", __name__)

# Erster Teil der Web-Adresse je Bereich der App (ios/SakuKern/…/Ziel.swift). Treffer, die woandershin führen (Analyse,
# Alle Seiten, Einführung), und Befehle, die eine Einstellung umschalten, lässt die Schnittstelle weg
IN_DER_APP = {"", "fahrplan", "keiko", "rechnen", "shiken", "michi", "niwa", "sensei", "einstellungen"}
EBENE = {1: "Prüfungsbereich", 2: "Thema", 3: "Unterthema"}


def in_der_app(pfad: str) -> bool:
    return urlsplit(pfad).path.strip("/").split("/")[0] in IN_DER_APP


def _treffer(art: str, titel: str, ziel: str, untertitel: str | None = None, status: str | None = None) -> dict:
    return {"art": art, "titel": titel, "untertitel": untertitel or None, "ziel": ziel, "status": status}


@bp.get("/suche")
def index():
    q = request.args.get("q", "").strip()[:100]
    con = db()
    e = suche.ergebnis(con, q)
    gruppen = [
        ("Themen", [_treffer("thema", t["name"], url_for("niwa.index", thema=t["id"]), EBENE[t["ebene"]]) for t in e["themen"]]),
        ("Fachbegriffe", [_treffer("begriff", b["name"], url_for("niwa.index", begriff=b["id"]), anzahl(b["n"], "Fundstelle", "Fundstellen"))
                          for b in suche.begriffe_zu(con, q)]),
        ("Teilaufgaben", [_treffer("teilaufgabe", f"{t['termin']} · Aufgabe {t['aufgabe_nr']} {t['kennung']}",
                                   url_for("keiko.index", teilaufgabe=t["teilaufgabe_id"]),
                                   do_truncate(current_app.jinja_env, klartext(t["text"]), 96), t["status"]) for t in e["treffer"]]),
        ("Befehle", [_treffer("befehl", name, url_for(ziel[0], **ziel[1])) for _, name, _, ziel in e["befehle"] if ziel[0] != "einstellung"]),
        ("Seiten" if q else "Bereiche", [_treffer("seite", name, url_for(ziel[0], **ziel[1]), wort) for _, name, wort, ziel in e["seiten"]]),
    ]
    gruppen = [{"titel": titel, "treffer": passend} for titel, treffer in gruppen if (passend := [t for t in treffer if in_der_app(t["ziel"])])]
    return {"q": q, "gruppen": gruppen,
            "hinweis": f"Nichts gefunden für „{q}“. Versuch einen Wortteil, etwa „netz“." if q and not gruppen else None}
