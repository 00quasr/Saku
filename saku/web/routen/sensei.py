"""Sensei 先生: Tutor-Modi als Server-Sent Events, Antwort prüfen, Punkte vorschlagen, Frag Sensei."""

import base64
import re
import time
import uuid
from collections.abc import Iterator
from contextlib import closing

from flask import Blueprint, Response, abort, current_app, render_template, request, stream_with_context

from saku.db import liste, verbinden
from saku.lernen import operatoren, simulation
from saku.sensei import client, prompts, suche, werkzeuge
from saku.web import db, ganzzahl, markdown_zu_html

bp = Blueprint("sensei", __name__, url_prefix="/sensei")

MODI = {
    "tipp": "Tipp",
    "erklaeren": "Erklären",
    "pruefen": "Antwort prüfen",
    "variante": "Ähnliche Übung",
    "thema": "Thema erklären",
    "chat": "Frag Sensei",
    "fachgespraech": "Fachgespräch",
}
# Kurze Antworten (Tipp: höchstens drei Sätze, Thema: höchstens 200 Wörter) über das schnelle Modell mit wenig Tokens;
# Erklären, Variante mit Musterlösung, Chat und Fachgespräch brauchen das starke
SCHNELL = {"tipp": 1000, "thema": 2000}
BEWERTUNGEN = {1: "Nicht gewusst", 2: "Teilweise", 3: "Gewusst"}

# Sätze der Sprechblasen und des Panels, hier statt im Template: die App zeigt dieselben (api/sensei.py)
KI_UEBUNG = "KI-Übung, keine IHK-Aufgabe"
OHNE_LOESUNG = ("Zu dieser Teilaufgabe gibt es keinen offiziellen Lösungshinweis. "
                "Sensei erklärt trotzdem, prüf seine Antwort kritisch.")
OHNE_LOESUNG_BEWERTUNG = "Zu dieser Teilaufgabe gibt es keinen offiziellen Lösungshinweis. Die Bewertung ist nur eine Schätzung."
ABGELAUFEN = "Diese Antwort ist abgelaufen. Frag Sensei einfach noch einmal."
EINLEITUNG = ("Frag nach allem, was in den Prüfungen vorkam, z. B. „Was wurde zu Normalisierung schon gefragt?“ "
              "Sensei sucht die passenden Aufgaben und nennt sie als Quelle.")
BEISPIELFRAGE = "Was wurde zu SQL-Joins schon gefragt?"

NICHT_ERREICHBAR = "Sensei ist gerade nicht erreichbar. Der Lösungshinweis bleibt sichtbar, versuch es gleich noch einmal."
PAUSIERT = "Sensei ist während der Simulation pausiert."
OHNE_SCHLUESSEL = "Sensei braucht einen API-Schlüssel: Trag ANTHROPIC_API_KEY (Claude) oder GROQ_API_KEY (Groq, kostenlos) in die Datei .env ein und starte Saku neu."

# Offene Anfragen bis der Stream sie abholt; die App läuft lokal, ein Dict reicht
anfragen: dict[str, dict] = {}


class Meldung(Exception):
    """Ein Satz statt einer Antwort: Sensei ist aus oder pausiert, oder die Eingabe fehlt. fehler: Sensei war nicht erreichbar."""

    def __init__(self, text: str, fehler: bool = False):
        super().__init__(text)
        self.fehler = fehler


def sse(ereignis: str, daten: str) -> str:
    zeilen = "\n".join(f"data: {zeile}" for zeile in daten.split("\n"))
    return f"event: {ereignis}\n{zeilen}\n\n"


def sse_antwort(ereignisse: Iterator[str]) -> Response:
    """Ereignisse als Strom; der Kontext der Anfrage bleibt, bis der Strom endet oder der Empfänger ihn schließt."""
    return Response(stream_with_context(ereignisse), mimetype="text/event-stream", headers={"Cache-Control": "no-cache"})


def gespraech_kennung(text: str) -> str:
    """Die Kennung eines Gesprächs, wie Browser oder App sie mitschicken; fehlt sie oder ist sie ungültig, eine neue."""
    return text if re.fullmatch(r"[0-9a-f]{32}", text) else uuid.uuid4().hex


def vorschlag(punkte: float, max_punkte: float) -> int:
    """Bewertung, die Sensei vorschlägt: ab 80 % 3 Gewusst, ab 40 % 2 Teilweise, sonst 1."""
    anteil = punkte / max_punkte if max_punkte else 0
    return 3 if anteil >= 0.8 else 2 if anteil >= 0.4 else 1


def pausiert(con) -> bool:
    """Läuft eine Simulation? Abgelaufene beendet laufende() vorher, sonst bliebe Sensei für immer pausiert."""
    return simulation.laufende(con) is not None


@bp.app_context_processor
def panel_kontext():
    return {"sensei_pausiert": lambda: pausiert(db()), "neues_gespraech": lambda: uuid.uuid4().hex,
            "sensei_einleitung": EINLEITUNG, "sensei_beispielfrage": BEISPIELFRAGE}


def _id(name: str) -> int | None:
    return ganzzahl(request.values.get(name, "").strip())


def _meldung(text: str, fehler: bool = False):
    return render_template("sensei/_meldung.html", meldung=text, fehler=fehler)


def _speichern(con, gespraech, rolle, modus, inhalt, teilaufgabe_id=None, thema_id=None) -> None:
    modus = "chat" if modus == "fachgespraech" else modus  # das Gespräch hält die gespraech-ID zusammen; CHECK kennt nur die alten Modi
    con.execute(
        "INSERT INTO sensei_nachricht (gespraech, rolle, modus, inhalt, teilaufgabe_id, thema_id) VALUES (?, ?, ?, ?, ?, ?)",
        (gespraech, rolle, modus, inhalt, teilaufgabe_id, thema_id))
    con.commit()


def _zeichnung(daten_url: str) -> bytes | None:
    """Hochgeladene Zeichnung aus einer data-URL (PNG, JPEG, WebP, höchstens 5 MB), sonst None."""
    treffer = re.fullmatch(r"data:image/(?:png|jpeg|webp);base64,([A-Za-z0-9+/=]+)", daten_url.strip())
    if not treffer:
        return None
    try:
        roh = base64.b64decode(treffer.group(1), validate=True)
    except ValueError:
        return None
    return roh if len(roh) <= 5 * 1024 * 1024 else None


def _bewerten(con, t, antwort: str, rolle: str = "stark", zeichnung: bytes | None = None) -> dict:
    """Antwort gegen den Lösungshinweis prüfen (strukturiert). Der automatische Vorschlag beim Aufdecken nimmt
    das schnelle Modell (ein paar Zehntel Cent), „Prüfen“ (P) das starke."""
    text = (f"{prompts.kontext(con, t)}\n\n{prompts.ANWEISUNG['pruefen']}\n{operatoren.fuer_sensei(t['inhalt'] or t['text'])}"
            f"\n\n<antwort>\n{antwort}\n</antwort>")
    bilder = []
    if zeichnung:
        # Zeichnungen vergleicht das starke Modell: Bild „Zeichnung“ gegen die Lösungshinweise als Bild
        rolle = "stark"
        loesung = [current_app.config["DATEN"] / p for p in liste(t["loesung_bilder"])[:2]]
        bilder = [("Zeichnung", zeichnung)] + [(f"Lösungshinweis {i}", p) for i, p in enumerate(loesung, 1) if p.exists()]
        text += ("\n\nDie Antwort ist eine Zeichnung (Bild „Zeichnung“). Vergleiche sie inhaltlich mit dem Lösungshinweis "
                 "(Text und Bilder „Lösungshinweis“). Ungenaue Handschrift oder Layout kosten keine Punkte, fachliche Fehler schon.")
    b = client.strukturiert(con, "vorschlag" if rolle == "schnell" else "pruefen", rolle, prompts.SYSTEM, text,
                            prompts.BEWERTUNG, max_tokens=1500, bilder=bilder)
    b["max_punkte"] = t["punkte"] or b["max_punkte"]
    b["punkte"] = min(max(b["punkte"], 0), b["max_punkte"])
    # Lücken für Heute: nur die der letzten Bewertung je Teilaufgabe zählen
    ops = operatoren.erkennen(t["inhalt"] or t["text"])
    con.execute("DELETE FROM luecke WHERE teilaufgabe_id = ?", (t["id"],))
    con.executemany("INSERT INTO luecke (teilaufgabe_id, text, operator) VALUES (?, ?, ?)",
                    [(t["id"], f, ops[0]["schluessel"] if ops else None) for f in b["fehlt"] if f.strip()])
    con.commit()
    return b


@bp.get("/")
def index():
    return render_template("sensei/index.html", modi=MODI)


def anlegen(modus: str, werte, teilaufgabe_id: int | None, thema_id: int | None) -> dict:
    """Prüft eine Anfrage und legt sie an, für Web und App (api/sensei.py). werte: frage, gespraech, antwort, zeichnung und
    automatisch als Text. Liefert, was die Sprechblase zeigt: bei „pruefen“ die Bewertung (b, wert, wort), sonst anfrage_id
    für den Strom. Wirft Meldung, wenn es statt einer Antwort nur einen Satz gibt."""
    if modus not in MODI:
        abort(404)
    con = db()
    if not current_app.config["SENSEI_BEREIT"]:
        raise Meldung(OHNE_SCHLUESSEL)
    if pausiert(con):
        raise Meldung(PAUSIERT)

    t = prompts.teilaufgabe(con, teilaufgabe_id) if teilaufgabe_id else None
    frage = werte.get("frage", "").strip()
    if modus in ("tipp", "erklaeren", "pruefen", "variante") and t is None:
        abort(400)
    if modus == "thema" and not (thema_id and con.execute("SELECT 1 FROM thema WHERE id = ?", (thema_id,)).fetchone()):
        abort(400)
    if modus == "chat" and not frage:
        raise Meldung("Schreib deine Frage ins Feld, dann antwortet Sensei.")
    if modus == "fachgespraech":
        if not projekt_text():
            raise Meldung("Lade zuerst deinen Projektantrag oder deine Dokumentation hoch.")
        frage = frage or "Bitte beginne das Fachgespräch mit deiner ersten Frage."

    gespraech = gespraech_kennung(werte.get("gespraech", "") if modus in ("chat", "fachgespraech") else "")

    if modus == "pruefen":
        antwort = werte.get("antwort", "").strip()
        zeichnung = _zeichnung(werte.get("zeichnung", ""))
        if not antwort and not zeichnung:
            raise Meldung("Schreib zuerst deine Antwort ins Feld oder lade eine Zeichnung hoch, dann prüft Sensei sie.")
        automatisch = werte.get("automatisch") == "1"
        try:
            b = _bewerten(con, t, antwort or "(siehe Zeichnung)", "schnell" if automatisch else "stark", zeichnung)
        except client.KiFehler:
            raise Meldung(NICHT_ERREICHBAR, fehler=True) from None
        wert = vorschlag(b["punkte"], b["max_punkte"])
        _speichern(con, gespraech, "user", modus, antwort, teilaufgabe_id)
        _speichern(con, gespraech, "assistant", modus,
                   f"{prompts.zahl(b['punkte'])} von {prompts.zahl(b['max_punkte'])} Punkten. "
                   f"Richtig: {'; '.join(b['richtig']) or '–'}. Fehlt: {'; '.join(b['fehlt']) or '–'}. {b['hinweis']}",
                   teilaufgabe_id)
        return {"b": b, "wert": wert, "wort": BEWERTUNGEN[wert], "t_id": teilaufgabe_id,
                "titel": "Vorschlag zu deiner Antwort" if automatisch else MODI[modus],
                "ohne_loesung": None if prompts.hat_loesung(t) else OHNE_LOESUNG_BEWERTUNG}

    _speichern(con, gespraech, "user", modus, frage if modus in ("chat", "fachgespraech") else MODI[modus], teilaufgabe_id, thema_id)
    anfrage_id = uuid.uuid4().hex
    anfragen[anfrage_id] = {"modus": modus, "gespraech": gespraech, "frage": frage,
                            "teilaufgabe_id": teilaufgabe_id if t else None, "thema_id": thema_id,
                            "rechnen": t is not None and t["typ"] == "berechnen",
                            "projekt": projekt_text() if modus == "fachgespraech" else ""}
    return {"anfrage_id": anfrage_id, "titel": MODI[modus], "frage": frage,
            "kennzeichen": KI_UEBUNG if modus == "variante" else None,
            "ohne_loesung": OHNE_LOESUNG if t is not None and modus != "chat" and not prompts.hat_loesung(t) else None,
            "bezug": t and f"{t['termin']} · Aufgabe {t['nummer']} {t['kennung']}"}


@bp.post("/<modus>")
def anfrage(modus):
    """Legt eine Anfrage an und liefert die leere Sprechblase, die sich per SSE den Text holt."""
    try:
        blase = anlegen(modus, request.form, _id("teilaufgabe"), _id("thema"))
    except Meldung as meldung:
        return _meldung(str(meldung), fehler=meldung.fehler)
    if modus == "pruefen":
        return render_template("sensei/_bewertung.html", zahl=prompts.zahl, **blase)
    return render_template("sensei/_chat.html" if modus in ("chat", "fachgespraech") else "sensei/_blase.html", **blase)


@bp.post("/punkte")
def punkte():
    """Shiken-Auswertung: Sensei schlägt Punkte vor, übernommen wird nur per Knopf.
    Nicht pausiert: die Auswertung kommt erst nach der Abgabe."""
    con = db()
    t = prompts.teilaufgabe(con, _id("teilaufgabe") or 0)
    feld_id = request.form.get("feld_id", "")
    if t is None or not re.fullmatch(r"[\w-]+", feld_id):
        abort(400)
    if not current_app.config["SENSEI_BEREIT"]:
        return _meldung(OHNE_SCHLUESSEL)
    antwort = request.form.get("antwort", "").strip()
    if not antwort:
        b = {"punkte": 0, "max_punkte": t["punkte"] or 0, "hinweis": "Ohne Antwort gibt es keine Punkte."}
    else:
        try:
            b = _bewerten(con, t, antwort)
        except client.KiFehler:
            return _meldung(NICHT_ERREICHBAR, fehler=True)
    return render_template("sensei/_punkte.html", b=b, feld_id=feld_id, zahl=prompts.zahl)


def _verlauf(con, gespraech: str) -> list[dict]:
    """Bisherige Fragen und Antworten des Gesprächs (ohne die gerade gestellte Frage)."""
    zeilen = con.execute("SELECT rolle, inhalt FROM sensei_nachricht WHERE gespraech = ? ORDER BY id",
                         (gespraech,)).fetchall()[:-1]
    paare = []
    for frage, antwort in zip(zeilen, zeilen[1:]):
        if frage["rolle"] == "user" and antwort["rolle"] == "assistant":
            paare += [{"role": "user", "content": frage["inhalt"]}, {"role": "assistant", "content": antwort["inhalt"]}]
    return paare[-20:]


def projekt_text() -> str:
    """Hochgeladene Projektdokumentation als Text (lokal in data/projekt), leer ohne Upload."""
    pfad = current_app.config["DATEN"] / "projekt" / "text.md"
    return pfad.read_text(encoding="utf-8") if pfad.exists() else ""


def _nachrichten(con, anfrage: dict) -> list[dict]:
    modus = anfrage["modus"]
    if modus == "fachgespraech":
        return [*_verlauf(con, anfrage["gespraech"]), {"role": "user", "content": anfrage["frage"]}]
    if modus == "chat":
        dazu = (anfrage["teilaufgabe_id"],) if anfrage["teilaufgabe_id"] else ()
        frage = anfrage["frage"]
        if anfrage["thema_id"]:
            thema = con.execute("SELECT name FROM thema WHERE id = ?", (anfrage["thema_id"],)).fetchone()
            frage = f"(Ich schaue gerade auf das Thema „{thema['name']}“.)\n{frage}" if thema else frage
        return [*_verlauf(con, anfrage["gespraech"]),
                prompts.nachricht(suche.kontext(con, anfrage["frage"], dazu), f"{prompts.ANWEISUNG['chat']}\n\n{frage}")]
    if modus == "thema":
        return [prompts.nachricht(prompts.thema_kontext(con, anfrage["thema_id"]), prompts.ANWEISUNG["thema"])]
    t = prompts.teilaufgabe(con, anfrage["teilaufgabe_id"])
    return [prompts.nachricht(prompts.kontext(con, t), prompts.ANWEISUNG[modus],
                              prompts.bilder(t, current_app.config["DATEN"]))]


def strom(anfrage: dict | None) -> Iterator[tuple[str, str]]:
    """Die Antwort auf eine Anfrage für Web und App (api/sensei.py): ("delta", bisheriger Text als Markdown) höchstens alle
    80 ms, am Ende ("fertig", ganzer Text) oder statt einer Antwort der Satz, warum es keine gibt ("abgelaufen", "fehler").
    Sie bleibt im Verlauf, auch abgebrochen. Braucht den Kontext der Anfrage (sse_antwort)."""
    if anfrage is None:
        yield "abgelaufen", ABGELAUFEN
        return
    con = verbinden(current_app.config["DB_PFAD"])
    teile, gespeichert, zuletzt = [], False, 0.0
    try:
        # Rechenaufgaben: Sensei darf Zahlensysteme exakt von Python umrechnen lassen
        ki = werkzeuge.stream if anfrage["rechnen"] else client.stream
        fach = anfrage["modus"] == "fachgespraech"
        system = prompts.fachgespraech_system(anfrage["projekt"]) if fach else prompts.SYSTEM
        modell = {"rolle": "schnell", "max_tokens": SCHNELL[anfrage["modus"]]} if anfrage["modus"] in SCHNELL else {}
        # closing: bricht der Empfänger ab, protokolliert der Stream seinen Verbrauch, bevor con zugeht
        with closing(ki(con, "fachgespraech" if fach else "tutor", system, _nachrichten(con, anfrage), **modell)) as stuecke:
            for stueck in stuecke:
                teile.append(stueck)
                # schon beim Schreiben zeigen; gedrosselt, sonst rendert der Browser jedes Wort neu
                if time.monotonic() - zuletzt >= 0.08:
                    zuletzt = time.monotonic()
                    yield "delta", "".join(teile)
        text = "".join(teile)
        _speichern(con, anfrage["gespraech"], "assistant", anfrage["modus"], text,
                   anfrage["teilaufgabe_id"], anfrage["thema_id"])
        gespeichert = True
        yield "fertig", text
    except client.KiFehler:
        yield "fehler", NICHT_ERREICHBAR
    finally:
        if teile and not gespeichert:  # abgebrochen: die schon bezahlte Teilantwort nicht verlieren
            _speichern(con, anfrage["gespraech"], "assistant", anfrage["modus"], "".join(teile),
                       anfrage["teilaufgabe_id"], anfrage["thema_id"])
        con.close()


@bp.get("/stream/<anfrage_id>")
def stream(anfrage_id):
    """Antwort als Server-Sent Events: `delta` (bisheriger Text als Markdown-HTML, höchstens alle 80 ms) und am Ende
    `fertig` (Markdown-HTML mit Quellen-Links)."""
    anfrage = anfragen.pop(anfrage_id, None)

    def ereignisse():
        # closing: schließt der Browser die Verbindung, endet auch die Antwort sofort und speichert, was schon da ist
        with closing(strom(anfrage)) as stuecke:
            for art, text in stuecke:
                if art == "delta":
                    yield sse("delta", markdown_zu_html(text))
                elif art == "fertig":
                    yield sse("fertig", suche.quellen_links(db(), markdown_zu_html(text)))
                # Immer mit fertig enden, sonst verbindet sich die SSE-Erweiterung neu
                elif art == "abgelaufen":
                    yield sse("fertig", f'<p class="gedaempft">{text}</p>')
                else:
                    yield sse("fertig", f'<p class="hinweis hinweis--fehler">{text}</p>')

    return sse_antwort(ereignisse())
