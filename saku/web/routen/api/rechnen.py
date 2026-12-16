"""Rechnen 算 für die App (docs/API.md): dieselben Funktionen wie saku/web/routen/rechnen.py, dort stehen auch die Sätze.
Aufgaben entstehen aus dem Seed, geprüft und gespeichert wird hier; die App zeigt die Felder nativ, Frage, Rechenweg und
Formeln als Dokument."""

import random
import time

from flask import Blueprint, abort, request, url_for
from markupsafe import Markup

from saku.lernen import probepruefung, rechnen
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


def _aufgabe(art: str, seed: int, werkzeuge: bool = True, a: rechnen.Aufgabe | None = None) -> dict:
    """Eine Aufgabe ohne ihre Lösung. tabelle: Eingabetabelle, jede Zelle Text oder der Name eines Felds aus felder.
    werkzeuge: „Ausführen“ und die Beispieldaten für SQL und Pseudocode (im Sprint nicht, wie im Web). a: schon erzeugt."""
    a, kopf = a or rechnen.erzeugen(art, seed), rechnen.ARTEN[art]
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
    """Arten nach Gruppen mit Stand, dazu Tagesziel, Zahl der fälligen Arten und die Eckdaten von Sprint und Probeprüfung."""
    con = db()
    stand, faellig = web.stand(con), web.faellige(con)
    gerechnet, richtig = web.heute_gerechnet(con)

    def eintrag(a: rechnen.Art) -> dict:
        return {"art": a.slug, "titel": a.titel, "beschreibung": a.beschreibung, "faellig": a.slug in faellig,
                "letzte": stand[a.slug]["letzte"], "stand": stand[a.slug]["satz"]}
    return {"heute": {"gerechnet": gerechnet, "richtig": richtig, "ziel": web.tagesziel(con)},  # ziel 0: kein Tagesziel
            "faellig": len(faellig), "sprint": _sprint_eckdaten(), "probe": {"anzahl": probepruefung.ANZAHL, "minuten": probepruefung.MINUTEN},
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


# --- Probeprüfung: liegt wie im Web als Zeile in probepruefung, ihre Nummer steht in der Adresse ------------------------

def _heft(con, zeile) -> dict:
    """Das Heft einer Probeprüfung: solange sie läuft die Aufgaben mit den gespeicherten Eingaben und der Restzeit, nach der
    Abgabe dazu das Ergebnis in der Gestalt des Sprints. Ausführen gibt es nur, solange sie läuft (wie im Web)."""
    w = web.probe_heft_werte(con, zeile)
    aufgaben, fertig = w["aufgaben"], w["fertig"]
    return {
        "id": zeile["id"], "umfang": w["umfang_text"], "daten": w["daten"], "zeitplan": w["zeitplan"],
        "minuten": zeile["dauer_min"], "rest": w["rest"],  # Sekunden; bei 0 gibt die App ab
        "aufgaben": [{"titel": x["titel"], "zeit": x["zeit"], "herkunft": x["herkunft"], "punkte_text": x["punkte_satz"],
                      "aufgabe": _aufgabe(x["art"].slug, x["seed"], not fertig, x["aufgabe"]),
                      "eingaben": [{"name": name, "wert": wert} for name, wert in x["eingaben"].items()]} for x in aufgaben],
        "ergebnis": {
            "punkte_text": w["punkte_satz"].striptags(), "note_text": w["note_satz"], "bestanden": w["bestanden"], "hinweis": w["hinweis"],
            "aufgaben": [{"punkte_text": web.punkte_von(x["erreicht"], x["punkte"]), "felder": _felder(x["aufgabe"], x["eingaben"], x["werte"]),
                          "rechenweg_offen": x["weg_offen"],
                          "rechenweg_html": _stueck("aufgabe-inhalt rechnen-weg", x["aufgabe"].rechenweg, True, x["aufgabe"].weg_struktogramm)}
                         for x in aufgaben]} if fertig else None,
    }


def _aus_dem_rumpf():
    """wert(nummer, feld) für web.probe_eingaben aus {eingaben: [[{name, wert}]]}, je Aufgabe eine Liste wie beim Sprint."""
    roh = _rumpf().get("eingaben")
    je = [{str(x.get("name")): x.get("wert") for x in _liste(e)} for e in (roh if isinstance(roh, list) else [])]
    return lambda nummer, feld: je[nummer - 1].get(feld) if nummer <= len(je) else None


@bp.get("/probe")
def probe():
    """Startseite der Probeprüfung: Aufbau, Umfang, die laufende (ihre Nummer) und der Verlauf mit Punkten und Note. Der Umfang
    steht überall in Worten: die App zeigt ihn an und kennt die Schlüssel der Lernpfade nicht."""
    s = web.probe_start(db())
    return {"ueberschrift": s["ueberschrift"], "umfang": s["umfang_text"], "knopf": s["knopf"], "laufend": s["laufend"] and s["laufend"]["id"],
            "verlauf": [{"id": p["id"], "datum": p["datum"], "umfang": web.umfang_name(p["pfad"]), "punkte_text": p.get("punkte_text"),
                         "note_text": p.get("note_text"), "bestanden": p["bestanden"], "ergebnis": p["ergebnis"]} for p in s["verlauf"]]}


@bp.post("/probe/neu")
def probe_neu():
    """Eine neue Probeprüfung, oder die laufende statt einer zweiten; zurück kommt ihr Heft."""
    con = db()
    return _heft(con, web.probe_oder_404(con, web.probe_beginnen(con)))


@bp.get("/probe/<int:pp_id>")
def probe_heft(pp_id):
    con = db()
    return _heft(con, web.probe_oder_404(con, pp_id))


@bp.post("/probe/<int:pp_id>/speichern")
def probe_speichern(pp_id):
    """{eingaben: [[{name, wert}]]} zwischenspeichern; text sagt, wann, oder dass schon abgegeben ist."""
    con = db()
    return {"text": web.probe_sichern(con, web.probe_oder_404(con, pp_id), _aus_dem_rumpf())}


@bp.post("/probe/<int:pp_id>/abgeben")
def probe_abgeben(pp_id):
    """Abgabe oder Zeit um, {eingaben: [[{name, wert}]]}: speichern und einmal auswerten wie im Web; zurück kommt das Heft
    mit dem Ergebnis. Doppelt abgegeben zählt einmal, die zweite Abgabe ändert nichts."""
    con = db()
    web.probe_einreichen(con, web.probe_oder_404(con, pp_id), _aus_dem_rumpf())
    return _heft(con, web.probe_oder_404(con, pp_id))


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
