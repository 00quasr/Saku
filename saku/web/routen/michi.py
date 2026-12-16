"""Michi 道: der Lernpfad aus Trittsteinen. Station mit Einführung, Übungen und Mini-Test.
Sätze und Entscheidungen stehen hier und nicht in den Templates: die App zeigt dieselben (api/michi.py)."""

import math

from flask import Blueprint, abort, redirect, render_template, request, url_for
from markupsafe import Markup

from saku.db import einstellung
from saku.lernen import antwort, karten, pfad, rechnen, stichpunkte
from saku.sensei.prompts import zahl
from saku.web import db, seite_oder_fragment
from saku.web.routen.rechnen import stand

bp = Blueprint("michi", __name__, url_prefix="/michi")

SATZ = {
    "ohne_einfuehrung": "Für diese Station gibt es noch keine Einführung. Starte die Analyse erneut oder frag Sensei nach dem Thema.",
    "anleitung": "Anklickbare Teilaufgaben und SQL mit Beispieldaten prüft Saku selbst. Die anderen bearbeitest du im Kopf oder "
                 "auf Papier, deckst die Lösung auf und vergibst dir ehrlich Punkte.",
    "ohne_aufgaben": "Diese Station hat noch keine Teilaufgaben mit Punkten. Ohne Punkte lässt sich kein Mini-Test auswerten.",
    "ohne_pruefen": "Ohne Prüfen wertet Saku die Antwort beim Auswerten selbst aus.",
    "nur_abgleich": "Saku gleicht Stichpunkte ab, die Punkte vergibst du.",
}


def testart(t: dict) -> str:
    """Wie eine Teilaufgabe im Mini-Test zu Punkten kommt: „pruefen“ (anklickbar oder SQL mit Sandbox, Saku wertet aus),
    „vergleichen“ (Freitext: Stichpunkt-Abgleich als Hinweis) oder „selbst“ (Lösung aufdecken und selbst bewerten)."""
    if antwort.pruefbar(t["antwort"]) or (t["loesung_sql"] and t["sandbox"]):
        return "pruefen"
    return "vergleichen" if not t["antwort"] or t["antwort"]["art"] == "frei" else "selbst"


@bp.context_processor
def _fuer_templates() -> dict:
    return {"satz": SATZ, "testart": testart}


def stationen(con) -> list[dict]:
    """pfad.stationen, dazu in Worten, was der Pfad zu jeder Station sagt: wo sie liegt, ihr Stand, wie viel sicher ist."""
    liste = pfad.stationen(con)
    for s in liste:
        s["ort"] = f"Station {s['position']} von {len(liste)}"
        s["stand"], s["stand_text"] = (("aktuell", "du bist hier") if s["aktuell"] else ("gesperrt", "gesperrt") if s["gesperrt"]
                                       else ("leer", "ohne Teilaufgaben") if not s["gesamt"] else ("geschafft", "geschafft"))
        s["fortschritt"] = f"{s['sicher']} von {s['gesamt']} sicher"
    return liste


def station_oder_404(con, station_id: int) -> tuple[dict, list[dict]]:
    liste = stationen(con)
    station = next((s for s in liste if s["id"] == station_id), None)
    if station is None:
        abort(404)
    return station, liste


def pfad_kontext(con) -> dict:
    """Der Lernpfad: die Stationen und wo man steht; ohne Stationen der Satz, warum es noch keinen Pfad gibt."""
    liste = stationen(con)
    if liste:
        aktuell = next((s for s in liste if s["aktuell"]), None)
        return {"stationen": liste, "leer": None, "stand": aktuell["ort"] if aktuell else f"Alle {len(liste)} Stationen geschafft"}
    if not con.execute("SELECT 1 FROM teilaufgabe LIMIT 1").fetchone():
        leer = Markup("Noch ist der Garten leer. Lege deine Prüfungen in <code>data/pdfs</code> und starte die Analyse.")
    else:
        leer = Markup('Noch gibt es keinen Lernpfad. Die Analyse legt ihn im Schritt <code>lernpfad</code> an. '
                      '<a href="%s">Üben</a> kannst du trotzdem schon.') % url_for("keiko.index")
    return {"stationen": [], "leer": leer, "stand": None}


@bp.get("/")
def index():
    return render_template("michi/index.html", stufen=pfad.STUFEN, **pfad_kontext(db()))


def station_kontext(con, station_id: int) -> dict:
    """Die Station mit Einführung, Übungen, Rechentraining und dem Stand ihres Mini-Tests; 404, wenn es sie nicht gibt."""
    s, liste = station_oder_404(con, station_id)
    letzter = con.execute(
        "SELECT punkte_erreicht, punkte_moeglich, bestanden FROM stationstest WHERE station_id = ? AND beendet_am IS NOT NULL "
        "ORDER BY id DESC LIMIT 1", (station_id,)).fetchone()
    schwelle = float(einstellung(con, "stationstest_schwelle", "0.8"))
    teilaufgaben = karten.lade(con, pfad.teilaufgaben(con, station_id))
    return {
        "station": s, "teilaufgaben": teilaufgaben,
        "einfuehrung": con.execute("SELECT einfuehrung FROM station WHERE id = ?", (station_id,)).fetchone()[0],
        "gesperrt_hinweis": gesperrt_hinweis(s, liste),
        "ueben": url_for("keiko.index", thema=s["themen"]) if teilaufgaben else None,
        "rechentraining": _rechentraining(con, s["themen"]),
        "test_satz": f"Bis zu fünf Teilaufgaben aus dieser Station. Ab {round(100 * schwelle)} % der Punkte ist die Station geschafft"
                     f"{'' if s['bestanden'] else ', und die nächste wird frei'}.",
        "zuletzt": letzter and f"Zuletzt: {zahl(letzter['punkte_erreicht'])} von {zahl(letzter['punkte_moeglich'])} Punkten · "
                               f"{'bestanden' if letzter['bestanden'] else 'noch nicht bestanden'}",
    }


def gesperrt_hinweis(s: dict, liste: list[dict]) -> Markup | None:
    """Auf einer gesperrten Station: welche zuerst dran ist. Die Umbrüche standen so im Template, die Seite bleibt gleich."""
    aktuell = next((v for v in liste if v["aktuell"]), None)
    if not (s["gesperrt"] and aktuell):
        return None
    return Markup('Diese Station ist noch gesperrt. Schaffe zuerst den Mini-Test von\n    <a href="%s">Station %s: %s</a>.\n'
                  '    Üben kannst du die Teilaufgaben trotzdem jederzeit.') % (
        url_for("michi.station", station_id=aktuell["id"]), aktuell["position"], aktuell["titel"])


@bp.get("/<int:station_id>")
def station(station_id):
    return render_template("michi/station.html", stufen=pfad.STUFEN, **station_kontext(db(), station_id))


def _rechentraining(con, themen: list[int]) -> list[dict]:
    """Rechenarten zu den Themen der Station und ihren Unterthemen (höchstens drei), mit dem Stand der letzten fünf Versuche
    in Worten. Nur zum Anzeigen: Freischalten und Mini-Test hängen nicht davon ab."""
    if not themen:
        return []
    namen = [z[0] for z in con.execute(
        f"SELECT th.name FROM v_thema_vorfahr v JOIN thema th ON th.id = v.thema_id WHERE v.vorfahr_id IN ({','.join('?' * len(themen))}) "
        "ORDER BY th.ebene, th.position", themen)]
    versuche = stand(con)
    return [{"art": a, "stand": Markup('<span class="zahl">%s von %s</span> zuletzt richtig') % (sum(letzte), len(letzte))
             if (letzte := versuche[a.slug]["letzte"][-5:]) else Markup("noch nicht gerechnet")} for a in rechnen.passende(namen)[:3]]


def test_oeffnen(con, station_id: int) -> list[dict]:
    """Zieht die Teilaufgaben für einen Mini-Test und öffnet ihn; ohne Teilaufgaben mit Punkten gibt es keinen."""
    aufgaben = karten.lade(con, pfad.testaufgaben(con, station_id))
    if aufgaben:
        pfad.test_starten(con, station_id)
    return aufgaben


def test_punkte(con, ids: list[int], angabe, eigene) -> dict[int, float]:
    """Punkte je Teilaufgabe für pfad.test_auswerten. angabe(id): die selbst vergebenen als Text („1,5“) oder nichts; dann
    wertet Saku anklickbare und SQL mit Sandbox selbst aus (eigene(t): Eingabe und Text), alles andere zählt 0. Keine Zahl: 400."""
    punkte = {t["id"]: v["punkte"] for t in karten.lade(con, [i for i in ids if not angabe(i)])
              if (v := antwort.vorschlag(con, t, *eigene(t)))}
    for t_id in (i for i in ids if i not in punkte):
        try:
            punkte[t_id] = wert = float((angabe(t_id) or "0").replace(",", "."))
            if not math.isfinite(wert):
                raise ValueError
        except ValueError:
            abort(400)
    return punkte


def test_ergebnis(con, s: dict, punkte: dict[int, float]) -> dict:
    """Wertet den offenen Mini-Test aus (400 ohne offenen) und sagt, wie es ausging und wie es weitergeht; weiter sind
    Knöpfe mit Ziel, der erste ist der naheliegende."""
    if not (e := pfad.test_auswerten(con, s["id"], punkte)):
        abort(400)  # kein Mini-Test geöffnet
    naechste = next((n for n in pfad.stationen(con) if n["position"] > s["position"]), None)
    prozent = round(100 * e["erreicht"] / e["moeglich"]) if e["moeglich"] else 0
    zum_pfad = {"titel": "Zum Lernpfad", "pfad": url_for("michi.index")}
    if e["bestanden"] and naechste:
        text = f"Station {naechste['position']} ist jetzt frei."
        weiter = [{"titel": f"Weiter zu {naechste['titel']}", "pfad": url_for("michi.station", station_id=naechste["id"])}, zum_pfad]
    elif e["bestanden"]:
        text, weiter = "Das war die letzte Station. Der ganze Pfad ist geschafft.", [zum_pfad]
    else:
        text = "Übe die Teilaufgaben dieser Station und versuch es dann noch einmal."
        weiter = [{"titel": "Jetzt üben", "pfad": url_for("keiko.index", thema=s["themen"])},
                  {"titel": "Noch einmal", "pfad": url_for("michi.test", station_id=s["id"])}]
    return e | {"titel": "Station geschafft." if e["bestanden"] else "Noch nicht.",
                "punkte": f"{zahl(e['erreicht'])} von {zahl(e['moeglich'])} Punkten · {prozent} %",
                "noetig": f"nötig: {round(100 * e['schwelle'])} %", "text": text, "weiter": weiter}


@bp.route("/<int:station_id>/test", methods=["GET", "POST"])
def test(station_id):
    con = db()
    s, _ = station_oder_404(con, station_id)
    if s["gesperrt"]:  # Der Pfad sperrt nur sich selbst; geübt wird in Keiko
        return redirect(url_for("michi.station", station_id=station_id))
    if request.method == "GET":
        return render_template("michi/test.html", station=s, aufgaben=test_oeffnen(con, station_id))

    ids = request.form.getlist("teilaufgabe", type=int)
    # nicht geprüft, also ohne Punkte: anklickbare und SQL mit Sandbox wertet Saku selbst aus
    punkte = test_punkte(con, ids, lambda t_id: request.form.get(f"punkte-{t_id}"), _eigene)
    return seite_oder_fragment("michi/test.html", "michi/_ergebnis.html", station=s, ergebnis=test_ergebnis(con, s, punkte))


def _eigene(t: dict) -> tuple[dict | None, str | None]:
    """Antwort einer Teilaufgabe im Mini-Test: anklickbar (antwort-<id>-…, wie in der Simulation) oder SQL (antwort-<id>)."""
    eingabe = antwort.eingabe(request.form, f"antwort-{t['id']}-") if antwort.pruefbar(t["antwort"]) else None
    return eingabe, request.form.get(f"antwort-{t['id']}")


def pruefung(con, t: dict, eingabe: dict | None, eigene: str | None) -> dict:
    """Eine Teilaufgabe im Mini-Test prüfen: v ist der Vorschlag für die Punkte (antwort.vorschlag), die änderbar bleiben.
    Freitext (verglichen): Lösung und Stichpunkt-Abgleich als Hinweis, die Punkte bleiben leer. Sonst gibt es nichts zu prüfen: 400."""
    v = antwort.vorschlag(con, t, eingabe, eigene)
    frei = not v and not antwort.pruefbar(t["antwort"]) and not t["loesung_sql"]
    if not (v or frei):
        abort(400)
    return {"v": v, "verglichen": frei, "hinweis": stichpunkte.fuer_teilaufgabe(t, eigene) if frei else None}


@bp.post("/<int:station_id>/test/<int:t_id>/pruefen")
def test_pruefen(station_id, t_id):
    con = db()
    station, _ = station_oder_404(con, station_id)
    t = next(iter(karten.lade(con, [t_id])), None) or abort(404)
    eingabe, eigene = _eigene(t)
    return render_template("michi/_testaufgabe.html", t=t, eingabe=eingabe, eigene=eigene, station=station,
                           **pruefung(con, t, eingabe, eigene))
