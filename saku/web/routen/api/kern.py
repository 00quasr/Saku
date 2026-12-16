"""Server-Auskunft und Anmeldung für die App."""

from flask import Blueprint, abort, current_app, request, session

from saku.db import einstellung
from saku.web import db
from saku.web.routen import anmeldung

bp = Blueprint("kern", __name__)


@bp.get("/server")
def server():
    """Frei ohne Anmeldung: sagt der App, ob die Adresse stimmt und ob sie ein Passwort braucht; mehr erst danach."""
    angemeldet = not current_app.config["PASSWORT"] or bool(session.get("angemeldet"))
    antwort = {"name": "Saku", "api": 1, "passwort": bool(current_app.config["PASSWORT"]), "angemeldet": angemeldet}
    if angemeldet:
        antwort |= {"sensei": current_app.config["SENSEI_BEREIT"], "farbschema": einstellung(db(), "farbschema", "dunkel")}
    return antwort


@bp.post("/anmelden")
def anmelden():
    if current_app.config["PASSWORT"]:
        status = anmeldung.versuchen(str((request.get_json(silent=True) or {}).get("passwort", "")))
        if status != 200:
            abort(status, anmeldung.MELDUNG[status])
    return {"angemeldet": True}


@bp.post("/abmelden")
def abmelden():
    session.clear()
    return {"angemeldet": False}
