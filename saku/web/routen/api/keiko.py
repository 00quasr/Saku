"""Üben (Keiko) für die App: Karte, Lösung, Prüfen, Bewerten. Gerechnet wird in saku/web/routen/keiko.py und saku/lernen,
hier entsteht nur das JSON; reicher Inhalt kommt aus den Makros der Web-Oberfläche."""

from flask import Blueprint, abort, get_template_attribute, render_template, request, url_for
from markupsafe import Markup

from saku.lernen import antwort, karten, operatoren, sql, stichpunkte
from saku.web import db
from saku.web.routen import keiko as web
from saku.web.routen.api import baustein, dokument

bp = Blueprint("keiko", __name__, url_prefix="/keiko")

BAUSTEINE = "keiko/_bausteine.html"
# wie das Makro ergebnis: Zeichen zum Sehen, Worte zum Vorlesen
ZEICHEN = {1: "✗", 2: "~", 3: "✓"}
WORTE = {1: "nicht gewusst", 2: "teilweise", 3: "gewusst"}
KNOEPFE = {1: "Nicht gewusst", 2: "Teilweise", 3: "Gewusst"}
URTEIL = {3: "Richtig.", 2: "Teilweise richtig.", 1: "Leider falsch."}


def _satz(makro: str, *args) -> str:
    """Text eines Makros der Web-Oberfläche ohne Auszeichnung: dieselben Worte wie im Browser."""
    return get_template_attribute(BAUSTEINE, makro)(*args).striptags()


def _verweis(titel: str, endpunkt: str, **werte) -> dict:
    return {"titel": titel, "pfad": url_for(endpunkt, **werte)}


# --- Teilaufgabe und Eingabe (auch für Simulation und Mini-Test gedacht: Teilaufgabe.swift, Antwort.swift) ---

def eingabefeld(t: dict) -> dict:
    """Welche Eingabe die App zeigt, entschieden wie im Makro antwortfeld: ohne Optionen, Ziele oder Tabelle bleibt
    Freitext. Die Lösung (richtig) geht nicht mit, ausgewertet wird hier."""
    a = t["antwort"] or {}
    # fehlt ein Feld (ältere Aufbereitung), zeigt das Makro einfach nichts; die App braucht alle
    art, optionen, ziele, vorlage = a.get("art"), a.get("optionen") or [], a.get("ziele") or [], a.get("vorlage") or ""
    zeilen = antwort.tabelle(vorlage) if art == "tabelle" else []
    noetig = {"einfach": optionen, "mehrfach": optionen, "reihenfolge": optionen, "zuordnung": optionen and ziele,
              "zahl": True, "tabelle": zeilen, "code": True, "sql": True}
    art = art if noetig.get(art) else "frei"
    return {"art": art, "optionen": optionen, "ziele": ziele, "einheit": a.get("einheit") or "", "vorlage": vorlage,
            "zeilen": zeilen, "sandbox": art == "sql" and bool(t["sandbox"])}


def teilaufgabe(t: dict) -> dict:
    """Eine Teilaufgabe (karten.lade) für die App: Kontext und Aufgabe als Dokument, die Eingabe als Daten."""
    return {
        "id": t["id"], "kennung": _satz("kennung", t), "status": t["status"],
        "punkte": t["punkte"], "punkte_text": f"{_satz('punkte', t['punkte'])} Punkte" if t["punkte"] else None,
        "kontext_html": baustein(BAUSTEINE, "kontext", t),
        "aufgabe_html": baustein(BAUSTEINE, "aufgabe", t, interaktiv=True),
        "antwort": eingabefeld(t),
        "pruefbar": bool(antwort.pruefbar(t["antwort"]) or (t["sandbox"] and t["loesung_sql"])),
    }


def eingabe(roh) -> dict:
    """Die Eingabe der App (AntwortWert) in der Gestalt von antwort.eingabe, dazu text (Freitext, Code, SQL, Tabelle).
    position und ziel kommen als Paare: Schlüssel wie „A“ überstünden die Umschrift der Schlüssel in Swift nicht."""
    roh = roh if isinstance(roh, dict) else {}

    def paare(name: str, feld: str) -> dict:
        return {str(p.get("wert", "")): str(p.get(feld, "")) for p in _liste(roh.get(name)) if isinstance(p, dict)}
    return {"wahl": [str(w) for w in _liste(roh.get("wahl"))], "zahl": str(roh.get("zahl") or ""),
            "position": paare("position", "platz"), "ziel": paare("ziel", "ziel"), "text": str(roh.get("text") or "")}


def marken(a: dict, eingabe: dict, werte: dict) -> list[dict]:
    """Nach dem Prüfen je Option richtig, falsch oder nichts und was dabeisteht, wie das Makro antwortfeld."""
    optionen = a.get("optionen") or []
    if a["art"] in ("einfach", "mehrfach"):  # die richtigen bekommen den Haken, falsch ist nur, was gewählt wurde
        return [{"wert": o["wert"], "hinweis": None,
                 "richtig": True if o["wert"] in a["richtig"] else False if o["wert"] in eingabe["wahl"] else None}
                for o in optionen]
    if a["art"] == "zahl":
        return [{"wert": "zahl", "richtig": werte["zahl"],
                 "hinweis": None if werte["zahl"] else f"Richtig: {a['richtig'][0]} {a.get('einheit') or ''}".strip()}]
    return [{"wert": o["wert"], "richtig": werte.get(o["wert"]),
             "hinweis": f"Platz {a['richtig'].index(o['wert']) + 1}" if a["art"] == "reihenfolge" and o["wert"] in a["richtig"] else None}
            for o in optionen]


# --- Karte und Abschluss ---

def _stand(stand: dict, ergebnis: dict) -> str:
    """„Fehlerkorb · zuletzt ✗ heute · noch 2× „Gewusst“ bis sicher“, wie die Zeile in keiko/_karte.html."""
    teile = [stand["art"]]
    if stand["letzte"]:
        teile.append("zuletzt " + " · ".join(f"{ergebnis[b['ergebnis']]} {b['tag']}" for b in stand["letzte"]))
    if stand["noch"]:
        teile.append(f"noch {stand['noch']}× „Gewusst“ bis sicher")
    return " · ".join(teile)


def _karte(k: dict) -> dict:
    t, muster, rechenart = k["karte"], k["muster"], k["rechenart"]
    return {
        "teilaufgabe": teilaufgabe(t), "markiert": bool(t["markiert"]), "thema_pfad": k["thema_pfad"],
        "stand": _stand(k["stand"], ZEICHEN), "stand_vorlesen": _stand(k["stand"], WORTE),
        "warum": " · ".join(k["stand"]["warum"]) or None,
        "hinweis": "Ähnlich wie eben, aus einem anderen Jahrgang: dieselbe Idee noch einmal." if k["ist_variante"] else None,
        "operatoren": [{"name": o["name"], "erklaerung": o["erklaerung"]} for o in operatoren.erkennen(t["inhalt"] or t["text"])],
        "muster": _verweis(f"Muster {muster['name']} · {muster['n']}× in {muster['pruefungen']} Prüfungen",
                           "keiko.index", muster=muster["id"]) if muster and muster["pruefungen"] > 1 else None,
        "rechenart": _verweis(rechenart.titel, "rechnen.aufgabe", art=rechenart.slug) if rechenart else None,
        "aehnlich": [_verweis(f"{a['termin']} · {a['aufgabe_nr']} {a['kennung']}", "keiko.index", teilaufgabe=a["teilaufgabe_id"])
                     for a in k["aehnlich"]],
    }


def _abschluss(k: dict) -> dict:
    n = len(k["zustand"]["runde"])
    if k["katalog_leer"]:
        titel, text = "Noch nichts zu üben.", "Noch ist der Garten leer. Lege deine Prüfungen in data/pdfs und starte die Analyse."
    elif k["art"] == "tagesziel":
        titel, text = "Tagesziel geschafft.", "Gute Arbeit."  # die App setzt お疲れ様 dazu
    elif k["art"] == "runde":
        titel, text = "Runde geschafft.", f"{n} {'Teilaufgabe' if n == 1 else 'Teilaufgaben'} in „{k['rundenname']}“."
    else:
        titel, text = k["leer_text"], None
    weiter = [_verweis("Zu Heute", "heute.index")]
    if k["art"] == "tagesziel" and (k["neu"] or k["rot"]):
        weiter.insert(0, _verweis("Weiter üben", "keiko.index", extra=1))
    weiter += [_verweis(f"{web.MODI[modus]} · {k[zahl]}", "keiko.index", modus=modus)
               for modus, zahl in (("fehler", "rot"), ("neu", "neu"), ("markiert", "markiert")) if k[zahl]]
    # Grundwissen kommt dazu, sobald die App die Begriffs-Karten zeigt
    return {
        "art": k["art"], "titel": titel, "text": text, "weiter": weiter,
        "sicher_heute": [_verweis(_satz("kennung", s), "keiko.index", teilaufgabe=s["teilaufgabe_id"]) for s in k["sicher_heute"]],
        "lernserie": k["lernserie"], "lernserie_text": f"{'Tag' if k['lernserie'] == 1 else 'Tage'} in Folge gelernt",
    }


def _runde(k: dict) -> dict:
    """Karte oder Abschluss samt Stand der Runde (keiko.runde_kontext). zustand schickt die App bei jedem Aufruf unverändert
    zurück, wie die Web-Oberfläche ihre versteckten Formularfelder."""
    return {
        "zustand": k["zustand"] | {"start": k.get("start")},
        "rundenname": k["rundenname"], "erledigt": k["erledigt"], "gesamt": k["gesamt"],
        "rueckmeldung": _satz("rueckmeldung", k["eben"], k["sicher_geworden"]) or None,
        "karte": _karte(k) if k["karte"] else None,
        "abschluss": None if k["karte"] else _abschluss(k),
    }


# --- Eingaben der App ---

def _liste(wert) -> list:
    return wert if isinstance(wert, list) else []


def _zahl(wert, ganz: bool = False):
    """Zahl aus dem JSON der App, sonst None; true und false sind keine (in Python wären sie 1 und 0)."""
    return wert if type(wert) is int or (type(wert) is float and not ganz) else None


def _rumpf() -> dict:
    daten = request.get_json(silent=True)
    return daten if isinstance(daten, dict) else {}


def _zustand(daten: dict) -> tuple[dict, int | None]:
    """(Stand der Runde, Startzeit der Karte) aus dem zustand, den die App zurückschickt."""
    z = daten.get("zustand")
    z = z if isinstance(z, dict) else {}
    modus = z.get("modus")
    return web.zustand_aus(modus if isinstance(modus, str) else None, _liste(z.get("themen")), [z.get("muster")],
                           _liste(z.get("runde")), z.get("extra") is True), _zahl(z.get("start"), ganz=True)


# --- Routen ---

@bp.get("/karte")
def karte():
    """Die nächste Karte der Runde oder ihr Abschluss. Filter wie /keiko/: thema, muster, modus, extra, teilaufgabe."""
    con, werte = db(), request.args
    erste = werte.get("teilaufgabe", type=int)
    if erste:
        web.teilaufgabe_oder_404(con, erste)
    zustand = web.zustand_aus(werte.get("modus"), werte.getlist("thema"), werte.getlist("muster"), [], werte.get("extra") == "1")
    return _runde(web.runde_kontext(con, zustand, erste))


@bp.route("/<int:t_id>/loesung", methods=["GET", "POST"])
def loesung(t_id):
    """Lösungshinweis; mit der eigenen Antwort (antwort) bei Freitext dazu der Stichpunkt-Abgleich. Die App schickt sie
    per POST im Rumpf: eine lange Antwort passt in keine Adresse (gunicorn nimmt 4094 Zeichen)."""
    karte = web.teilaufgabe_oder_404(db(), t_id)
    eigene = str((_rumpf() if request.method == "POST" else request.args).get("antwort") or "").strip()
    a = stichpunkte.fuer_teilaufgabe(karte, eigene)
    return {"loesung_html": baustein(BAUSTEINE, "loesung", karte), "abgleich": a and {
        "titel": f"Stichpunkte der Musterlösung: {a['erkannt']} von {a['ziel']} erkannt"
                 + (f" · verlangt waren {a['verlangt']}" if a["verlangt"] else ""),
        "punkte": [{"erkannt": p["erkannt"], "teile": [{"text": stueck, "treffer": treffer} for stueck, treffer in p["teile"]]}
                   for p in a["punkte"]],
        "vorschlag": a["vorschlag"], "vorschlag_text": f"Vorschlag: {KNOEPFE[a['vorschlag']]} ({a['vorschlag']})",
        "hinweis": "Reiner Wortabgleich ohne KI, du entscheidest selbst.",
    }}


def _vergleich(vergleich: dict) -> str | None:
    """Erwartetes und eigenes Ergebnis je Tabelle, wie keiko/_pruefung.html."""
    tabelle, leer = get_template_attribute(BAUSTEINE, "sql_tabelle"), ("Nichts erwartet.", "Bei dir: nichts.")
    return dokument(Markup("").join(
        Markup('<div class="sql-vergleich">%s%s</div>') % tuple(
            tabelle(t) if t else Markup('<p class="klein gedaempft">%s</p>') % leer[i] for i, t in enumerate(paar))
        for paar in vergleich["tabellen"]))


@bp.post("/<int:t_id>/pruefen")
def pruefen(t_id):
    """Anklickbare Eingabe oder SQL (eingabe: der AntwortWert der App) automatisch prüfen: Urteil, Marken je Option und
    der Vorschlag für die Bewertung. Läuft die SQL-Anweisung nicht, 400 mit der Meldung und keine Bewertung."""
    con = db()
    karte, eigene = web.teilaufgabe_oder_404(con, t_id), eingabe(_rumpf().get("eingabe"))
    try:
        p = web.pruefung(con, karte, eigene["text"], eigene)
    except sql.SqlFehler as fehler:
        abort(400, f"{fehler} Korrigier die Anweisung oder lass dir die Lösung zeigen.")
    ergebnis, vergleich = p["ergebnis"], p.get("vergleich")
    erreicht = round((karte["punkte"] or 0) * {3: 1, 2: 0.5, 1: 0}[ergebnis], 1)  # wie keiko/_pruefung.html
    return {
        "ergebnis": ergebnis, "urteil": URTEIL[ergebnis],
        # punkte und zusammenfassung schickt die App beim Bewerten mit, punkte nur, wenn sie den Vorschlag übernimmt
        "punkte": erreicht, "zusammenfassung": p["zusammenfassung"],
        "punkte_text": f"{_satz('punkte', erreicht)} von {_satz('punkte', karte['punkte'])} Punkten" if karte["punkte"] else None,
        "marken": marken(karte["antwort"], p["eingabe"], p["werte"]) if "werte" in p else None,
        "hinweise": vergleich["hinweise"] if vergleich else [],
        "vergleich_html": _vergleich(vergleich) if vergleich and ergebnis < 3 else None,
        "loesung_html": baustein(BAUSTEINE, "loesung", karte)
        if karte["loesung_inhalt"] or karte["loesung_bilder"] or karte["loesung_text"] else None,
    }


def _sql(**kontext) -> dict:
    return {"ergebnis_html": dokument(Markup(render_template("keiko/_sql.html", **kontext)))}


@bp.post("/<int:t_id>/sql")
def sql_ausfuehren(t_id):
    """SQL (antwort) in der Sandbox ausführen: das Ergebnis als Dokument; läuft es nicht, 400 mit der Meldung von SQLite."""
    sandbox = web.sandbox_oder_404(t_id)
    try:
        return _sql(**sql.ausfuehren(*sandbox, str(_rumpf().get("antwort") or "")))
    except sql.SqlFehler as fehler:
        abort(400, str(fehler))


@bp.get("/<int:t_id>/tabellen")
def sql_tabellen(t_id):
    """Die erfundenen Beispieldaten der Sandbox."""
    return _sql(meldung="Beispieldaten", tabellen=sql.tabellen(*web.sandbox_oder_404(t_id)))


@bp.post("/<int:t_id>/bewerten")
def bewerten(t_id):
    """ergebnis 1, 2 oder 3 (punkte gehen vor), antwort als Text für den Verlauf; weiter mit der nächsten Karte."""
    con, daten = db(), _rumpf()
    zustand, start = _zustand(daten)
    sicher = web.bewertung(con, web.teilaufgabe_oder_404(con, t_id), zustand, _zahl(daten.get("ergebnis"), ganz=True),
                           _zahl(daten.get("punkte")), start, str(daten.get("antwort") or ""), daten.get("quelle"))
    return _runde(web.runde_kontext(con, zustand, sicher_geworden=sicher, eben=t_id))


@bp.post("/<int:t_id>/ueberspringen")
def ueberspringen(t_id):
    zustand, _ = _zustand(_rumpf())
    zustand["runde"].append(t_id)
    return _runde(web.runde_kontext(db(), zustand))


@bp.post("/zurueck")
def zurueck():
    """Die vorige Karte noch einmal; ihre Bewertung von eben wird zurückgenommen."""
    con = db()
    zustand, _ = _zustand(_rumpf())
    return _runde(web.runde_kontext(con, zustand, erste=web.einen_zurueck(con, zustand)))


@bp.post("/<int:t_id>/markieren")
def markieren(t_id):
    con = db()
    web.teilaufgabe_oder_404(con, t_id)
    return {"markiert": karten.markieren(con, t_id)}
