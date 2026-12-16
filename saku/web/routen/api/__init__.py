"""JSON-Schnittstelle für die iOS-App (docs/API.md). Je Bereich ein Modul mit eigenem Blueprint `bp`; jedes Modul dieses
Pakets meldet sich unten von selbst an, niemand muss dafür eine gemeinsame Datei anfassen."""

import importlib
import pkgutil

from flask import Blueprint, get_template_attribute, render_template, request, url_for
from markupsafe import Markup
from werkzeug.exceptions import HTTPException

bp = Blueprint("api", __name__, url_prefix="/api")

# deutsche Sätze statt der englischen von werkzeug; eigene Texte: abort(404, "Diese Teilaufgabe gibt es nicht.")
STANDARD = {400: "Die Anfrage ist ungültig.", 404: "Das gibt es nicht.", 405: "So geht das hier nicht."}


@bp.app_errorhandler(HTTPException)
def fehler(f: HTTPException):
    """Fehler unter /api als JSON, auch unbekannte Adressen und falsche Methoden (die kennen noch keinen Blueprint,
    deshalb für die ganze App angemeldet); alles andere bleibt die Seite von Flask."""
    if not request.path.startswith("/api/"):
        return f
    eigener_text = f.description != type(f).description
    return {"fehler": f.description if eigener_text else STANDARD.get(f.code or 500, f.name)}, f.code or 500


def dokument(fragment) -> str | None:
    """HTML-Stück als eigenständiges Dokument für die InhaltAnsicht der App (Felder, die auf _html enden): mit dem CSS
    der Web-Oberfläche, Formeln und Farbschema. Nur Markup (Makros, markdown_zu_html) gilt als HTML, gewöhnlicher Text wird
    entschärft. Leeres bleibt None, die App zeigt dann nichts."""
    return render_template("api/_inhalt.html", inhalt=fragment) if fragment and str(fragment).strip() else None


def prosa(markdown: str | None, formeln: bool = False, quellen: bool = False) -> str | None:
    """Markdown (Wissensseite, Rechenweg, Antwort von Sensei) als Dokument, gesetzt wie Fließtext der Web-Oberfläche.
    quellen: [T123] wird zum Link auf die Teilaufgabe, den die App im Bereich Üben öffnet."""
    from saku.web import db, markdown_zu_html
    if not (markdown or "").strip():
        return None
    html = markdown_zu_html(markdown, formeln)
    if quellen:
        from saku.sensei.suche import quellen_links
        html = quellen_links(db(), html)
    return dokument(Markup('<div class="prosa">%s</div>') % html)


def rumpf() -> dict:
    """Der JSON-Rumpf der Anfrage als Wörterbuch; alles andere (kein JSON, eine Liste, eine Zahl) zählt als leer."""
    daten = request.get_json(silent=True)
    return daten if isinstance(daten, dict) else {}


def verweis(titel: str, endpunkt: str, **werte) -> dict:
    """Sprung in einen Bereich: Titel und Web-Pfad, den die App mit wegweiser.oeffne öffnet."""
    return {"titel": titel, "pfad": url_for(endpunkt, **werte)}


def anzahl(n: int, ein: str, mehrere: str) -> str:
    """„1 Thema“, „3 Themen“."""
    return f"{n} {ein if n == 1 else mehrere}"


def baustein(vorlage: str, makro: str, *args, **kwargs) -> str | None:
    """Ein Makro der Web-Oberfläche als Dokument, z. B. baustein("keiko/_bausteine.html", "aufgabe", t): dieselbe
    Darstellung wie im Browser, ohne sie in Swift nachzubauen."""
    return dokument(get_template_attribute(vorlage, makro)(*args, **kwargs))


for _info in pkgutil.iter_modules(__path__):
    bp.register_blueprint(importlib.import_module(f"{__name__}.{_info.name}").bp)
