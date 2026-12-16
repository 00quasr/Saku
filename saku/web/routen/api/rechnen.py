"""Rechnen 算 für die App (docs/API.md): dieselben Funktionen wie saku/web/routen/rechnen.py. Aufgaben entstehen aus dem
Seed, geprüft und gespeichert wird hier; die App zeigt die Felder nativ, Frage, Rechenweg und Formeln als Dokument."""

import random
import time

from flask import Blueprint, abort, render_template_string, request, url_for
from markupsafe import Markup

from saku.lernen import rechnen
from saku.web import db, ganzzahl, markdown_zu_html
from saku.web.routen import api
from saku.web.routen import rechnen as web

bp = Blueprint("rechnen", __name__, url_prefix="/rechnen")

PLATZHALTER = {"datum": "TT.MM.JJJJ", "sql": "SELECT …", "code": "// dein Pseudocode"}
# die Sätze der Karte (rechnen/_karte.html), wenn nicht bewertet wird; {} ist die Meldung der Sandbox
KEINE_BEWERTUNG = {"leer": "Noch nichts eingetragen. Rechne erst, oder hol dir den Rechenweg.",
                   "sql_fehler": "{} Korrigier die Anweisung oder hol dir die Musterlösung.",
                   "code_fehler": "{} Korrigier den Pseudocode oder hol dir die Musterlösung."}
# Pseudocode: je Testfall erwartet und erhalten; SQL: was abweicht und beide Ergebnisse, aufgegeben das der Musterlösung.
# Gesetzt wie in rechnen/_karte.html (dort steht es mitten im Formular, deshalb hier noch einmal).
AUSWERTUNG = """{% import "keiko/_bausteine.html" as k %}
{% if vergleich.faelle %}{% if offen %}
<div class="tabelle-rahmen code-faelle">
  <table class="table">
    <thead><tr><th scope="col">Eingaben</th><th scope="col">Erwartet</th><th scope="col">Dein Programm</th></tr></thead>
    <tbody>
      {% for f in vergleich.faelle %}
      <tr class="code-fall--{{ 'richtig' if f.ok else 'falsch' }}">
        <td><code>{{ f.eingaben }}</code></td>
        <td><code>{{ f.erwartet or '(keine Ausgabe)' }}</code></td>
        <td><span class="rechnen-marke" aria-label="{{ 'richtig' if f.ok else 'falsch' }}">{{ '✓' if f.ok else '✕' }}</span>
          {% if f.abbruch %}<span class="code-abbruch">{{ f.erhalten }}</span>{% else %}<code>{{ f.erhalten or '(keine Ausgabe)' }}</code>{% endif %}</td>
      </tr>
      {% endfor %}
    </tbody>
  </table>
</div>
{% endif %}{% else %}
<div class="stapel rechnen-sql-vergleich">
  {% if vergleich.hinweise %}<ul class="sql-hinweise">{% for h in vergleich.hinweise %}<li>{{ h }}</li>{% endfor %}</ul>{% endif %}
  {% if offen %}{% for erwartet, eigenes in vergleich.tabellen %}
  <div class="sql-vergleich">{% for t in (erwartet, eigenes) if t %}{{ k.sql_tabelle(t) }}{% endfor %}</div>
  {% endfor %}{% endif %}
  {% if vergleich.muster %}<p class="etikett">Ergebnis der Musterlösung</p>{% for t in vergleich.muster %}{{ k.sql_tabelle(t) }}{% endfor %}{% endif %}
</div>
{% endif %}"""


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
                    "platzhalter": PLATZHALTER.get(f.typ)} for f in a.felder],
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


def _urteil(werte: dict[str, bool], vergleich: dict | None, aufgegeben: bool) -> tuple[int, str]:
    """Stufe (3 richtig, 2 teilweise, 1 falsch, 0 aufgegeben) und der Satz dazu, wie in rechnen/_karte.html."""
    n, faelle = sum(werte.values()), (vergleich or {}).get("faelle") or []
    if aufgegeben:
        return 0, "Hier ist der Rechenweg."
    if n == len(werte):
        return 3, "Richtig."
    if faelle:  # Pseudocode: Teilpunkte nach Testfällen
        return vergleich["ergebnis"], f"{sum(bool(f['ok']) for f in faelle)} von {len(faelle)} Testfällen bestanden."
    if n:
        return 2, f"{n} von {len(werte)} richtig."
    # SQL knapp daneben (richtige Zeilen, falsche Reihenfolge o. ä.): zählt nicht als gelöst, heißt aber nicht „falsch“
    return (2, "Fast richtig.") if vergleich and vergleich.get("ergebnis") == 2 else (1, "Leider falsch.")


@bp.get("")
def uebersicht():
    """Arten nach Gruppen mit Stand, dazu Tagesziel, Zahl der fälligen Arten und die Eckdaten des Sprints."""
    con = db()
    stand, faellig = web.stand(con), web.faellige(con)
    gerechnet, richtig = web.heute_gerechnet(con)

    def eintrag(a: rechnen.Art) -> dict:
        letzte, anzahl = stand[a.slug]["letzte"], stand[a.slug]["anzahl"]
        return {"art": a.slug, "titel": a.titel, "beschreibung": a.beschreibung, "faellig": a.slug in faellig, "letzte": letzte,
                "stand": f"{sum(letzte)} von {len(letzte)} zuletzt · {anzahl} gerechnet" if anzahl else "Noch nicht gerechnet"}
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

    def komma(x: float) -> str:
        return f"{x:g}".replace(".", ",")
    umgerechnet = f"{e['hundert']} von 100 umgerechnet, " if e["moeglich"] != 100 else ""
    ueberzogen = " (Zeit überschritten)" if e["dauer"] > web.SPRINT_MINUTEN * 60 else ""
    return {
        "punkte_text": f"{komma(e['erreicht'])} von {e['moeglich']} Punkten", "note_text": f"Note {e['note']} · {e['note_text']}",
        "bestanden": e["bestanden"],
        "hinweis": f"{umgerechnet}IHK-Notenschlüssel, bestanden ab 50 Punkten · {e['dauer'] // 60}:{e['dauer'] % 60:02d} min gebraucht{ueberzogen}",
        "aufgaben": [{"punkte_text": f"{komma(punkte)} von {web.SPRINT_PUNKTE} Punkten", "felder": _felder(a, ein, werte),
                      "rechenweg_html": _stueck("aufgabe-inhalt rechnen-weg", a.rechenweg, True)}
                     for (_, _, a), ein, werte, punkte in zip(aufgaben, eingaben, e["werte"], e["punkte_je"])],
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
        grund, meldung = next(iter(ergebnis.items()))
        abort(400, KEINE_BEWERTUNG[grund].format(meldung))
    werte, vergleich = ergebnis["werte"], ergebnis["vergleich"]
    stufe, urteil = _urteil(werte, vergleich, aufgegeben)
    p = web.in_pruefungen(con).get(art)
    return {
        "stufe": stufe, "urteil": urteil, "hinweis": "Zählt als nicht gelöst. Rechne die nächste selbst." if aufgegeben else None,
        "felder": _felder(a, eingaben, werte),
        "auswertung_html": vergleich and api.dokument(Markup(render_template_string(AUSWERTUNG, vergleich=vergleich, offen=not all(werte.values())))),
        "rechenweg_html": _stueck("aufgabe-inhalt rechnen-weg", a.rechenweg, True, a.weg_struktogramm),
        "formeln_html": _stueck("formel-text", kopf.formeln, True),
        # Gegenrichtung zu „Ähnliches rechnen“: echte Teilaufgaben zur Rechenart, ziel öffnet sie in Üben
        "in_pruefungen": p and {"text": f"In deinen Prüfungen: {p['anzahl']} {'Teilaufgabe' if p['anzahl'] == 1 else 'Teilaufgaben'} "
                                        f"zu {kopf.titel} · zuletzt {p['zuletzt']}", "ziel": url_for("keiko.index", thema=p["themen"])},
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
