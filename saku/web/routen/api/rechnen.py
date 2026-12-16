"""Rechnen 算 für die App (docs/API.md): dieselben Funktionen wie saku/web/routen/rechnen.py. Aufgaben entstehen aus dem
Seed, geprüft und gespeichert wird hier; die App zeigt die Felder nativ, Frage, Rechenweg und Formeln als Dokument."""

import random
import time

from flask import Blueprint, abort, request, url_for
from markupsafe import Markup

from saku.lernen import rechnen
from saku.web import db, ganzzahl, markdown_zu_html
from saku.web.routen import api
from saku.web.routen import rechnen as web

bp = Blueprint("rechnen", __name__, url_prefix="/rechnen")


def _rumpf() -> dict:
    daten = request.get_json(silent=True)
    return daten if isinstance(daten, dict) else {}


def _liste(wert) -> list[dict]:
    return [x if isinstance(x, dict) else {} for x in wert] if isinstance(wert, list) else []


def _zahl(wert) -> int | None:
    """Ganzzahl aus dem Rumpf, wie SQLite sie speichert (Seed, Startzeit); alles andere ist keine."""
    return wert if type(wert) is int and 0 <= wert < 2 ** 63 else None


def _eingaben(aufgabe: rechnen.Aufgabe, paare) -> dict[str, str]:
    """Eingaben als Liste [{name, wert}]: als Objekt schriebe der JSON-Kodierer der App die Feldnamen um (A → a)."""
    return web.eingaben_lesen(aufgabe, {str(x.get("name")): x.get("wert") for x in _liste(paare)}.get)


def _stueck(klasse: str, markdown: str, formeln: bool = False, danach="") -> str | None:
    """Markdown als Dokument, gesetzt wie in der Karte der Web-Oberfläche; danach: Bild dazu (Struktogramm, UML)."""
    if not (markdown or "").strip() and not danach:
        return None
    return api.dokument(Markup('<div class="prosa %s">%s</div>%s') % (klasse, markdown_zu_html(markdown, formeln), danach))


def _sprint_eckdaten() -> dict:
    return {"anzahl": web.SPRINT_AUFGABEN, "minuten": web.SPRINT_MINUTEN, "punkte": web.SPRINT_PUNKTE}


def _aufgabe(art: str, seed: int, werkzeuge: bool = True) -> dict:
    """Eine Aufgabe ohne ihre Lösung. tabelle: Eingabetabelle, jede Zelle Text oder der Name eines Felds aus felder.
    werkzeuge: „Ausführen“ und die Beispieldaten für SQL und Pseudocode (im Sprint nicht, wie im Web)."""
    a, kopf = rechnen.erzeugen(art, seed), rechnen.ARTEN[art]
    return {
        "art": art, "seed": seed, "gruppe": kopf.gruppe, "art_titel": kopf.titel, "titel": a.titel,
        "frage_html": _stueck("aufgabe-inhalt rechnen-frage", a.frage, danach=a.struktogramm),
        "felder": [{"name": f.name, "label": f.label, "typ": f.typ, "einheit": f.einheit, "optionen": f.optionen,
                    "platzhalter": web.PLATZHALTER.get(f.typ)} for f in a.felder],
        "tabelle": a.tabelle and {"kopf": [str(k) for k in a.tabelle[0]], "zeilen": [
            [{"text": z, "feld": None} if isinstance(z, str) else {"text": None, "feld": z.name} for z in zeile] for zeile in a.tabelle[1:]]},
        "ausfuehren": werkzeuge and bool(a.sandbox or a.testfaelle),
        "beispieldaten_html": api.dokument(Markup(web.sql_daten(a))) if werkzeuge and a.sandbox else None,
        "merkblatt_html": _stueck("formel-text", kopf.formeln, True) if a.testfaelle else None,
        "start": int(time.time()),  # kommt beim Prüfen zurück, daraus die Dauer
    }


def _felder(aufgabe: rechnen.Aufgabe, eingaben: dict[str, str], werte: dict[str, bool]) -> list[dict]:
    """Je Feld richtig oder falsch, bei falschen die Lösung (SQL und Pseudocode stehen im Rechenweg) und der Denkfehler."""
    hinweise = rechnen.denkfehler(aufgabe, eingaben)
    return [{"name": f.name, "richtig": werte[f.name], "denkfehler": hinweise.get(f.name),
             "loesung": None if werte[f.name] or f.typ in ("sql", "code") else f.anzeige or "leer"} for f in aufgabe.felder]


@bp.get("")
def uebersicht():
    """Arten nach Gruppen mit Stand, dazu Tagesziel, Zahl der fälligen Arten und die Eckdaten des Sprints."""
    con = db()
    stand, faellig = web.stand(con), web.faellige(con)
    gerechnet, richtig = web.heute_gerechnet(con)

    def eintrag(a: rechnen.Art) -> dict:
        return {"art": a.slug, "titel": a.titel, "beschreibung": a.beschreibung, "faellig": a.slug in faellig,
                "letzte": stand[a.slug]["letzte"], "stand": stand[a.slug]["satz"]}
    return {"heute": {"gerechnet": gerechnet, "richtig": richtig, "ziel": web.tagesziel(con)},  # ziel 0: kein Tagesziel
            "faellig": len(faellig), "sprint": _sprint_eckdaten(),
            "gruppen": [{"name": gruppe, "arten": [eintrag(a) for a in arten]} for gruppe, arten in web.arten_je_gruppe()]}


@bp.get("/formeln")
def formeln():
    """Formelsammlung, gruppiert wie die Übersicht; text ist der Quelltext der Karte für die Suche der App."""
    return {"gruppen": [{"name": gruppe, "karten": [
        {"art": a.slug, "titel": a.titel, "text": a.formeln, "formeln_html": _stueck("formel-text", a.formeln, True)}
        for a in arten]} for gruppe, arten in web.arten_je_gruppe()]}


@bp.get("/gemischt")
def gemischt():
    """Die nächste Aufgabe von „Gemischt üben“: eine fällige Art zuerst, sonst eine aus dem Umfang."""
    return _aufgabe(web.gemischte_art(db()), random.randrange(web.SEEDS))


@bp.get("/sprint")
def sprint():
    """Startseite des Sprints: wie viele Aufgaben, wie lange, wie viele Punkte je Aufgabe."""
    return _sprint_eckdaten()


@bp.get("/sprint/neu")
def sprint_neu():
    """Ein neuer Sprint. Nichts wird angelegt: Arten, Seeds und start schickt die App bei der Abgabe wieder mit."""
    return _sprint_eckdaten() | {"start": int(time.time()),
                                 "aufgaben": [_aufgabe(art, seed, werkzeuge=False) for art, seed in web.sprint_ziehen(db())]}


@bp.post("/sprint/abgeben")
def sprint_abgeben():
    """Abgabe oder Zeit um: {aufgaben: [{art, seed}], start, eingaben: [[{name, wert}]]}; Punkte, Note und Rechenwege."""
    daten = _rumpf()
    aufgaben = web.sprint_aufgaben((str(x.get("art")), str(_zahl(x.get("seed")))) for x in _liste(daten.get("aufgaben")))
    roh = daten.get("eingaben") if isinstance(daten.get("eingaben"), list) else []
    eingaben = [_eingaben(a, roh[i] if i < len(roh) else None) for i, (_, _, a) in enumerate(aufgaben)]
    e = web.sprint_auswerten(db(), aufgaben, eingaben, _zahl(daten.get("start")) or int(time.time()))

    return {
        "punkte_text": e["punkte_satz"].striptags(), "note_text": e["note_satz"], "bestanden": e["bestanden"], "hinweis": e["hinweis"],
        "aufgaben": [{"punkte_text": punkte, "felder": _felder(a, ein, werte), "rechenweg_offen": offen,
                      "rechenweg_html": _stueck("aufgabe-inhalt rechnen-weg", a.rechenweg, True)}
                     for (_, _, a), ein, werte, punkte, offen in zip(aufgaben, eingaben, e["werte"], e["punkte_je_satz"], e["weg_offen"])],
    }


@bp.get("/<art>")
def aufgabe(art):
    """Eine Aufgabe; ohne seed eine neue, der Seed steht in der Antwort (derselbe Seed, dieselbe Aufgabe)."""
    web.art_oder_404(art)
    seed = _zahl(ganzzahl(request.args.get("seed")))
    return _aufgabe(art, random.randrange(web.SEEDS) if seed is None else seed)


@bp.post("/<art>/pruefen")
def pruefen(art):
    """{seed, start, eingaben: [{name, wert}], aufgeben}: prüft und speichert wie die Karte im Web; aufgeben zeigt den
    Rechenweg und zählt als nicht gelöst. Nichts eingetragen oder SQL/Pseudocode läuft nicht: 400 mit dem Satz dazu."""
    kopf, daten = web.art_oder_404(art), _rumpf()
    if (seed := _zahl(daten.get("seed"))) is None:
        abort(400)
    a = rechnen.erzeugen(art, seed)
    eingaben, aufgegeben, con = _eingaben(a, daten.get("eingaben")), daten.get("aufgeben") is True, db()
    ergebnis = web.versuch(con, a, seed, eingaben, aufgegeben, _zahl(daten.get("start")))
    if "werte" not in ergebnis:
        abort(400, web.keine_bewertung(ergebnis) + ".")
    werte, vergleich = ergebnis["werte"], ergebnis["vergleich"]
    urteil = web.urteil(werte, vergleich, aufgegeben)
    p = web.in_pruefungen(con).get(art)
    return {
        "stufe": urteil["stufe"], "urteil": urteil["satz"], "hinweis": urteil["hinweis"],
        "felder": _felder(a, eingaben, werte),
        "auswertung_html": api.dokument(web.auswertung(vergleich, werte)),
        "rechenweg_html": _stueck("aufgabe-inhalt rechnen-weg", a.rechenweg, True, a.weg_struktogramm),
        "formeln_html": _stueck("formel-text", kopf.formeln, True),
        # Gegenrichtung zu „Ähnliches rechnen“: echte Teilaufgaben zur Rechenart, ziel öffnet sie in Üben
        "in_pruefungen": p and {"text": p["satz"].striptags(), "ziel": url_for("keiko.index", thema=p["themen"])},
    }


@bp.post("/<art>/ausfuehren")
def ausfuehren(art):
    """{seed, eingabe}: SQL oder Pseudocode ausprobieren wie „Ausführen“ im Web (Ergebnis oder Meldung); zählt nicht."""
    web.art_oder_404(art)
    daten = _rumpf()
    if (seed := _zahl(daten.get("seed"))) is None:
        abort(400)
    a = rechnen.erzeugen(art, seed)
    if not (a.sandbox or a.testfaelle):
        abort(404)
    lauf = web.sql_lauf if a.sandbox else web.code_lauf
    return {"ergebnis_html": api.dokument(Markup(lauf(a, str(daten.get("eingabe") or ""))))}
