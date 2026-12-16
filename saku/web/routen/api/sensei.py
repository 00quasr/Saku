"""Sensei für die App: Gespräch, Hilfe an der Karte, Begriff erklären. Anfrage, Strom, Protokoll und Sätze kommen aus den
Routen der Web-Oberfläche (routen/sensei.py, routen/niwa.py); hier entsteht nur das JSON und der Strom ohne HTML unterwegs.
Nichts hier ruft Sensei von selbst auf: jede Anfrage ist ein Tipp in der App."""

from contextlib import closing

from flask import Blueprint, abort, current_app, render_template, request
from markupsafe import Markup

from saku.sensei import client
from saku.sensei.prompts import zahl
from saku.web import db
from saku.web.routen import api, niwa
from saku.web.routen import sensei as web

bp = Blueprint("sensei", __name__)


def _nummer(wert) -> int | None:
    """Nummer aus dem JSON der App; alles andere (auch true und false) ist keine."""
    return wert if type(wert) is int and wert > 0 else None


@bp.get("/sensei")
def stand():
    """Ob Sensei antworten kann (sonst der Satz, warum nicht) und das Gespräch der App. Dessen Kennung (?gespraech=) merkt
    sich die App, wie der Browser sie im Formular trägt; ohne oder mit ungültiger beginnt ein neues."""
    con = db()
    hinweis = web.OHNE_SCHLUESSEL if not current_app.config["SENSEI_BEREIT"] else web.PAUSIERT if web.pausiert(con) else None
    gespraech = web.gespraech_kennung(request.args.get("gespraech", ""))
    # so viel, wie Sensei selbst vom Gespräch noch weiß (web._verlauf); in der App ist jede Antwort eine eigene Web-Ansicht
    zeilen = con.execute("SELECT rolle, inhalt FROM sensei_nachricht WHERE gespraech = ? ORDER BY id", (gespraech,)).fetchall()[-20:]
    return {
        "bereit": hinweis is None, "hinweis": hinweis, "einleitung": web.EINLEITUNG, "platzhalter": web.BEISPIELFRAGE,
        "gespraech": gespraech,
        "nachrichten": [{"von_sensei": z["rolle"] == "assistant", "text": z["inhalt"],
                         "antwort_html": api.prosa(z["inhalt"], quellen=True) if z["rolle"] == "assistant" else None} for z in zeilen],
    }


@bp.post("/sensei/<modus>")
def anfrage(modus):
    """Legt die Anfrage an wie POST /sensei/<modus> im Web (teilaufgabe, thema, frage, gespraech, antwort): die Kennung für
    den Strom oder bei „pruefen“ gleich die Bewertung. Kann Sensei nicht antworten, kommt der Satz als Fehler: 400, wenn er
    aus oder pausiert ist oder die Eingabe fehlt, 503, wenn er nicht erreichbar war."""
    if modus == "fachgespraech":  # gehört zur Prüfung und kommt mit ihr in die App
        abort(404)
    daten = request.get_json(silent=True)
    daten = daten if isinstance(daten, dict) else {}
    try:
        blase = web.anlegen(modus, {name: str(daten.get(name) or "") for name in ("frage", "gespraech", "antwort")},
                            _nummer(daten.get("teilaufgabe")), _nummer(daten.get("thema")))
    except web.Meldung as meldung:
        abort(503 if meldung.fehler else 400, str(meldung))
    b = blase.get("b")
    return {
        "anfrage": blase.get("anfrage_id"), "titel": blase["titel"], "kennzeichen": blase.get("kennzeichen"),
        "hinweis": blase["ohne_loesung"],
        # wie sensei/_bewertung.html; übernommen wird nur per Knopf (POST keiko/<id>/bewerten mit quelle „sensei“)
        "bewertung": b and {
            "punkte": b["punkte"], "punkte_text": f"{zahl(b['punkte'])} von {zahl(b['max_punkte'])} Punkten",
            "note": f"{current_app.jinja_env.globals['ihk_note'](b['punkte'], b['max_punkte'])} (geschätzt)",
            "richtig": b["richtig"], "fehlt": b["fehlt"], "hinweis": b["hinweis"],
            "vorschlag": blase["wert"], "vorschlag_text": f"Vorschlag: {zahl(b['punkte'])} Punkte · {blase['wort']}",
        },
    }


@bp.get("/sensei/stream/<anfrage_id>")
def stream(anfrage_id):
    """Die Antwort als Server-Sent Events, derselbe Strom wie /sensei/stream/<anfrage> im Web (web.strom: Protokoll,
    Drosselung, Verlauf): `delta` mit dem bisherigen Text als Markdown, am Ende `fertig` mit der ganzen Antwort als Dokument
    ([T123] als Link ins Üben) oder `fehler` mit dem Satz, warum es keine gibt (abgelaufen, nicht erreichbar)."""
    anfrage = web.anfragen.pop(anfrage_id, None)

    def ereignisse():
        with closing(web.strom(anfrage)) as stuecke:
            for art, text in stuecke:
                if art == "fertig":
                    text = api.prosa(text, quellen=True) or ""
                yield web.sse(art if art in ("delta", "fertig") else "fehler", text)

    return web.sse_antwort(ereignisse())


@bp.post("/begriffe/<int:begriff_id>/erklaeren")
def begriff_erklaeren(begriff_id):
    """Sensei erklärt den Fachbegriff wie POST /niwa/begriff/<id>/erklaeren; die Erklärung bleibt gespeichert und steht
    danach auch in /api/begriffe/<id>. Der Satz als Fehler wie bei den Anfragen: 400, wenn Sensei aus ist, 503, wenn er
    nicht erreichbar war."""
    try:
        begriff = niwa.erklaerung(begriff_id)
    except client.KiFehler as fehler:
        abort(503 if current_app.config["SENSEI_BEREIT"] else 400, str(fehler))
    return {"erklaerung_html": api.dokument(Markup(render_template("niwa/_erklaerung.html", begriff=begriff)))}
