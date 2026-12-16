"""Rechnen 算: generierte Rechenaufgaben wie in der AP1. ↵ prüft sofort, der Rechenweg erklärt, ↵ holt die nächste."""

import json
import random
import time
from datetime import datetime, timezone

from flask import Blueprint, abort, make_response, redirect, render_template, request, url_for
from markupsafe import Markup

from saku.db import einstellung
from saku.lernen import probepruefung, rechnen, simulation, sql
from saku.lernen.rechnen import pseudocode
from saku.web import BERUFE, db, ganzzahl, ist_fragment, seite_oder_fragment

bp = Blueprint("rechnen", __name__, url_prefix="/rechnen")

SEEDS = 10 ** 6
# Rechen-Sprint: so viele Aufgaben, so viele Minuten, so viele Punkte je Aufgabe (5 · 20 = 100 wie in der Prüfung)
SPRINT_AUFGABEN, SPRINT_MINUTEN, SPRINT_PUNKTE = 5, 15, 20
# Platzhalter leerer Eingaben je Feldtyp, in den Feldern der Web-Oberfläche (rechnen/_felder.html) und in der App
PLATZHALTER = {"datum": "TT.MM.JJJJ", "sql": "SELECT …", "code": "// dein Pseudocode"}
bp.add_app_template_global(PLATZHALTER, "rechnen_platzhalter")
# Sätze der Karte, wenn nicht bewertet wird; {} ist die Meldung der Sandbox. Ohne Schlusspunkt: im Web folgt erst der Tastenhinweis
KEINE_BEWERTUNG = {"leer": "Noch nichts eingetragen. Rechne erst, oder hol dir den Rechenweg",
                   "sql_fehler": "{} Korrigier die Anweisung oder hol dir die Musterlösung",
                   "code_fehler": "{} Korrigier den Pseudocode oder hol dir die Musterlösung"}


def zahl(wert) -> Markup:
    """Zahl in Tabellenziffern, wie die Web-Oberfläche sie setzt. Ein Satz damit geht als Markup ins Template; die App
    (routen/api) bekommt denselben Satz ohne das Markup: satz.striptags()."""
    return Markup('<span class="zahl">%s</span>') % wert


@bp.app_template_filter()
def komma(x: float) -> str:
    """Punkte wie im Heft: 12,5 und 20 statt 20.0."""
    return f"{x:g}".replace(".", ",")


def punkte_von(erreicht: float, moeglich: int) -> str:
    return f"{komma(erreicht)} von {moeglich} Punkten"


NOTENSCHLUESSEL = f"IHK-Notenschlüssel, bestanden ab {simulation.BESTANDEN_AB} Punkten"  # unter Sprint und Probeprüfung


def note_satz(note: int) -> str:
    return f"Note {note} · {simulation.NOTEN[note]}"


def stand(con) -> dict[str, dict]:
    """Je Art: wie viele Aufgaben gerechnet, die letzten zehn Ergebnisse (älteste zuerst, 1 = richtig), wann zuletzt (UTC)
    und beides als Satz."""
    stand = {a: {"anzahl": 0, "letzte": [], "zuletzt": None} for a in rechnen.ARTEN}
    for art, anzahl, zuletzt in con.execute("SELECT art, COUNT(*), MAX(zeitpunkt) FROM rechenuebung GROUP BY art"):
        if art in stand:
            stand[art] |= {"anzahl": anzahl, "zuletzt": datetime.fromisoformat(zuletzt)}
    for art, richtig in con.execute(
            "SELECT art, richtig FROM (SELECT id, art, richtig, ROW_NUMBER() OVER (PARTITION BY art ORDER BY id DESC) AS nr "
            "FROM rechenuebung) WHERE nr <= 10 ORDER BY id"):
        if art in stand:
            stand[art]["letzte"].append(richtig)
    for s in stand.values():  # der Satz in der Übersicht
        s["satz"] = f"{sum(s['letzte'])} von {len(s['letzte'])} zuletzt · {s['anzahl']} gerechnet" if s["anzahl"] else "Noch nicht gerechnet"
    return stand


def heute_gerechnet(con) -> tuple[int, int]:
    """(Aufgaben, davon richtig) seit heute früh, Ortszeit."""
    return tuple(con.execute("SELECT COUNT(*), COALESCE(SUM(richtig), 0) FROM rechenuebung "
                             "WHERE date(zeitpunkt, 'localtime') = date('now', 'localtime')").fetchone())


def tagesziel(con) -> int:
    """Rechenaufgaben am Tag aus den Einstellungen; 0 = aus. Das Tagesziel der Teilaufgaben bleibt davon unberührt."""
    return int(einstellung(con, "rechnen_ziel", "5") or 5)


def in_pruefungen(con) -> dict[str, dict]:
    """Je Rechenart die Teilaufgaben im Umfang, deren Themen zu ihr passen (rechnen.passende, umgekehrt): wie viele, zuletzt
    in welchem Termin, die Themen für „üben“ und der Satz dazu. Eine Abfrage für alle Arten; Arten ohne solche
    Teilaufgaben fehlen."""
    je_thema, namen = {}, {}
    for t_id, name, teilaufgabe, index, termin in con.execute(
            "SELECT z.thema_id, th.name, v.teilaufgabe_id, v.termin_index, v.termin FROM v_zuordnung z "
            "JOIN thema th ON th.id = z.thema_id JOIN v_teilaufgabe v ON v.teilaufgabe_id = z.teilaufgabe_id"):
        je_thema.setdefault(t_id, []).append((index, termin, teilaufgabe))
        namen[t_id] = name
    raus = {}
    for art, themen in rechnen.themen_je_art(namen.items()).items():
        teile = [x for t in themen for x in je_thema[t]]
        anzahl, zuletzt = len({x[2] for x in teile}), max(teile)[1]
        raus[art] = {"themen": themen, "anzahl": anzahl, "zuletzt": zuletzt, "satz": Markup("In deinen Prüfungen: %s %s zu %s · zuletzt %s") % (
            zahl(anzahl), "Teilaufgabe" if anzahl == 1 else "Teilaufgaben", rechnen.ARTEN[art].titel, zuletzt)}
    return raus


def arten_je_gruppe() -> list[tuple[str, list]]:
    """(Gruppe, Arten) in der Reihenfolge der Übersicht, leere Gruppen fallen weg."""
    gruppen = [(g, [a for a in rechnen.ARTEN.values() if a.gruppe == g]) for g in rechnen.GRUPPEN]
    return [(g, arten) for g, arten in gruppen if arten]


def art_oder_404(art: str) -> rechnen.Art:
    if art not in rechnen.ARTEN:
        abort(404)
    return rechnen.ARTEN[art]


def _kontext(art: str, seed: int, gemischt: bool, eingaben: dict | None = None, werte: dict | None = None,
             aufgegeben: bool = False) -> dict:
    naechste = url_for("rechnen.gemischt") if gemischt else url_for("rechnen.aufgabe", art=art, seed=random.randrange(SEEDS))
    return {"art": rechnen.ARTEN[art], "aufgabe": rechnen.erzeugen(art, seed), "seed": seed, "gemischt": gemischt,
            "start": int(time.time()), "eingaben": eingaben or {}, "werte": werte, "aufgegeben": aufgegeben,
            "naechste": naechste, "stand": stand(db())[art],
            "in_pruefungen": in_pruefungen(db()).get(art) if werte is not None else None}  # erst nach dem Prüfen zu sehen


@bp.get("/")
def index():
    con = db()
    return render_template("rechnen/index.html", gruppen=arten_je_gruppe(), stand=stand(con), heute=heute_gerechnet(con),
                           ziel=tagesziel(con), faellige_arten=faellige(con),  # „faellig“ ist schon die Zahl in der Seitenleiste
                           in_pruefungen=in_pruefungen(con))


@bp.get("/formeln")
def formeln():
    """Formelsammlung aller Arten, gruppiert wie die Übersicht; druckbar als Spickzettel."""
    return render_template("rechnen/formeln.html", gruppen=arten_je_gruppe())


def _quoten(con) -> dict[str, float]:
    return {a: sum(s["letzte"]) / len(s["letzte"]) for a, s in stand(con).items() if s["letzte"]}


def _pfad(con) -> str:
    return con.execute("SELECT pfad FROM v_umfang").fetchone()[0]


def faellige(con) -> list[str]:
    """Fällige Arten im Umfang des aktiven Lernpfads (siehe rechnen.plan)."""
    s = stand(con)
    arten = rechnen.im_umfang(_pfad(con))
    jetzt = datetime.now(timezone.utc).replace(tzinfo=None)  # rechenuebung.zeitpunkt ist UTC ohne Zone
    return rechnen.faellig(arten, {a: x["letzte"] for a, x in s.items()}, {a: x["zuletzt"] for a, x in s.items()}, jetzt)


def gemischte_art(con) -> str:
    """Bevorzugt eine fällige Art des Lernpfads, sonst eine aus dem Umfang; nach Gewicht: was zuletzt oft falsch war, kommt häufiger."""
    auswahl = faellige(con) or rechnen.im_umfang(_pfad(con))
    return rechnen.gemischt(random.Random(), _quoten(con), ohne=[a for a in rechnen.ARTEN if a not in auswahl])


@bp.get("/gemischt")
def gemischt():
    return redirect(url_for("rechnen.aufgabe", art=gemischte_art(db()), seed=random.randrange(SEEDS), gemischt=1))


@bp.get("/sprint")
def sprint():
    """Startseite des Sprints: was kommt, wie lange, wie bewertet wird."""
    return render_template("rechnen/sprint.html", aufgaben=None, anzahl=SPRINT_AUFGABEN, minuten=SPRINT_MINUTEN, punkte=SPRINT_PUNKTE)


def sprint_ziehen(con) -> list[tuple[str, int]]:
    """(Art, Seed): fünf verschiedene Arten aus dem Umfang des Lernpfads, gewichtet wie „Gemischt üben“."""
    rng, arten, quoten = random.Random(), [], _quoten(con)
    ausserhalb = [a for a in rechnen.ARTEN if a not in rechnen.im_umfang(_pfad(con)) or not rechnen.ARTEN[a].sprint]
    for _ in range(SPRINT_AUFGABEN):
        arten.append(rechnen.gemischt(rng, quoten, ohne=arten + ausserhalb))
    return [(art, rng.randrange(SEEDS)) for art in arten]


@bp.get("/sprint/neu")
def sprint_neu():
    """Arten, Seeds und Startzeit stehen in der Adresse."""
    return redirect(url_for("rechnen.sprint_lauf", a=[f"{art}:{seed}" for art, seed in sprint_ziehen(db())], start=int(time.time())))


def sprint_aufgaben(paare) -> list[tuple]:
    """(Art, Seed, Aufgabe) aus Paaren (Art, Seed als Text); keine Datenbank nötig, die Aufgaben entstehen aus den Seeds neu."""
    raus = []
    for art, seed in list(paare)[:SPRINT_AUFGABEN]:
        if art not in rechnen.ARTEN or (seed := ganzzahl(seed)) is None:
            abort(400)
        raus.append((rechnen.ARTEN[art], seed, rechnen.erzeugen(art, seed)))
    if not raus:
        abort(400)
    return raus


def sprint_auswerten(con, aufgaben: list[tuple], eingaben: list[dict], start: int) -> dict:
    """Abgabe oder Zeit um: Punkte je Aufgabe anteilig nach Feldern, Note; jede Aufgabe kommt als Versuch in rechenuebung.
    Zurück kommt das Ergebnis in Sätzen, für die Seite und die App."""
    werte = [probepruefung.bewerten(a, e) for (_, _, a), e in zip(aufgaben, eingaben)]
    punkte = [probepruefung.anteil(SPRINT_PUNKTE, w) for w in werte]
    dauer = min(max(int(time.time()) - start, 0), 3 * 3600)
    # Neu laden schickt das Formular noch einmal: dieselben Aufgaben seit dem Start nicht doppelt speichern
    schon = con.execute(f"SELECT COUNT(*) FROM rechenuebung WHERE zeitpunkt >= datetime(?, 'unixepoch') "
                        f"AND art || ':' || seed IN ({','.join('?' * len(aufgaben))})",
                        [start, *(f"{art.slug}:{seed}" for art, seed, _ in aufgaben)]).fetchone()[0]
    if not schon:
        con.executemany("INSERT INTO rechenuebung (art, seed, richtig, felder_richtig, felder_gesamt, dauer_s) VALUES (?, ?, ?, ?, ?, ?)",
                        [(art.slug, seed, int(all(w.values())), sum(w.values()), len(w), dauer // len(aufgaben))
                         for (art, seed, _), w in zip(aufgaben, werte)])
        con.commit()
    erreicht, moeglich = sum(punkte), SPRINT_PUNKTE * len(aufgaben)
    hundert = simulation.umrechnen(erreicht, moeglich)
    umgerechnet = f"{hundert} von 100 umgerechnet, " if moeglich != 100 else ""
    ueberzogen = " (Zeit überschritten)" if dauer > SPRINT_MINUTEN * 60 else ""
    return {"werte": werte, "punkte_je": punkte, "bestanden": hundert >= simulation.BESTANDEN_AB,
            "punkte_satz": Markup("%s von %s Punkten") % (zahl(komma(erreicht)), moeglich), "note_satz": note_satz(simulation.note(hundert)),
            "hinweis": f"{umgerechnet}{NOTENSCHLUESSEL} · {dauer // 60}:{dauer % 60:02d} min gebraucht{ueberzogen}",
            "punkte_je_satz": [punkte_von(p, SPRINT_PUNKTE) for p in punkte],
            "weg_offen": [p < SPRINT_PUNKTE for p in punkte]}  # volle Punkte: der Rechenweg bleibt zugeklappt


@bp.route("/sprint/lauf", methods=["GET", "POST"])
def sprint_lauf():
    """GET: alle Aufgaben mit Timer; POST (Abgabe oder Zeit um): Punkte je Aufgabe anteilig nach Feldern, Note, Rechenwege."""
    if request.method == "GET" and not request.args.getlist("a"):  # Lesezeichen oder Zurück ohne Aufgaben
        return redirect(url_for("rechnen.sprint"))
    aufgaben = sprint_aufgaben(w.partition(":")[::2] for w in request.values.getlist("a"))
    start = request.values.get("start", type=int) or int(time.time())
    kontext = {"aufgaben": aufgaben, "start": start, "ende": start + SPRINT_MINUTEN * 60, "minuten": SPRINT_MINUTEN,
               "punkte": SPRINT_PUNKTE, "eingaben": [{} for _ in aufgaben], "werte": None}
    if request.method == "GET":
        return render_template("rechnen/sprint.html", **kontext)
    eingaben = [{f.name: request.form.get(f"a{i}-{f.name}", "")[:200] for f in a.felder}
                for i, (_, _, a) in enumerate(aufgaben, start=1)]
    return render_template("rechnen/sprint.html", **kontext | {"eingaben": eingaben} | sprint_auswerten(db(), aufgaben, eingaben, start))


# --- Probeprüfung aus den Generatoren: wie die Simulation, aber unbegrenzt neu und sofort ausgewertet -------------------

def probe_oder_404(con, pp_id: int):
    zeile = con.execute("SELECT * FROM probepruefung WHERE id = ?", (pp_id,)).fetchone()
    if zeile is None or not (aufgaben := json.loads(zeile["aufgaben"])) or any(art not in rechnen.ARTEN for art, *_ in aufgaben):
        abort(404)  # eine Art, die es nicht mehr gibt, ergäbe eine andere Prüfung
    return zeile


def probe_eingaben(zeile, wert) -> dict[str, str]:
    """Die Eingaben aller Aufgaben, wie probepruefung sie speichert (a1-feld, a2-feld …); wert(nummer, feld) holt den Text
    aus dem Formular oder aus dem Rumpf der App."""
    return {f"a{i}-{feld}": text for i, x in enumerate(probepruefung.aufgaben(zeile), start=1)
            for feld, text in eingaben_lesen(x["aufgabe"], lambda feld: wert(i, feld)).items()}


def _formular(nummer: int, feld: str) -> str | None:
    return request.form.get(f"a{nummer}-{feld}")


def umfang_name(pfad: str) -> str:
    """Der Lernpfad einer Probeprüfung in Worten."""
    return "AP1 · Einrichten eines IT-gestützten Arbeitsplatzes" if pfad == "AP1" else f"AP2 · {BERUFE.get(pfad[4:], pfad)}"


def probe_start(con) -> dict:
    """Die Startseite, für die Seite und die App: wie die Prüfung aufgebaut ist, die laufende und der Verlauf mit Punkten,
    Note und Ergebnis in Worten."""
    laufend, verlauf = probepruefung.laufende(con), []
    for zeile in con.execute("SELECT *, strftime('%d.%m.%Y', gestartet_am, 'localtime') AS datum FROM probepruefung "
                             "ORDER BY gestartet_am DESC, id DESC"):
        p = dict(zeile) | {"laeuft": bool(laufend and laufend["id"] == zeile["id"]), "bestanden": None}
        if p["note"]:
            p["bestanden"] = p["punkte"] >= simulation.BESTANDEN_AB
            p |= {"punkte_text": komma(p["punkte"]), "note_text": f"{p['note']} · {simulation.NOTEN[p['note']]}",
                  "ergebnis": "Bestanden" if p["bestanden"] else "Noch nicht"}
        else:
            p["ergebnis"] = "Läuft" if p["laeuft"] else "Nicht abgegeben, öffnen wertet die gespeicherten Antworten aus"
        verlauf.append(p)
    return {"ueberschrift": f"{probepruefung.ANZAHL} Aufgaben, {probepruefung.MINUTEN} Minuten, 100 Punkte.",
            "umfang_text": umfang_name(_pfad(con)), "laufend": laufend, "verlauf": verlauf,
            "knopf": "Weiter zur Probeprüfung" if laufend else "Probeprüfung starten"}


def probe_beginnen(con) -> int:
    """Die laufende Probeprüfung oder eine neue."""
    laufend = probepruefung.laufende(con)
    return laufend["id"] if laufend else probepruefung.anlegen(con, _pfad(con), _quoten(con))


def probe_heft_werte(con, zeile) -> dict:
    """Das Heft für die Seite und die App: Aufgaben mit Punkten und Zeitplan, die Restzeit; nach der Abgabe Punkte je
    Aufgabe, Note und die Sätze des Ergebnisses."""
    rest, gebraucht = con.execute(
        "SELECT CAST((julianday(gestartet_am, '+' || dauer_min || ' minutes') - julianday('now')) * 86400 AS INTEGER), "
        "CAST((julianday(beendet_am) - julianday(gestartet_am)) * 86400 AS INTEGER) FROM probepruefung WHERE id = ?", (zeile["id"],)).fetchone()
    fertig, dauer, aufgaben = zeile["note"] is not None, zeile["dauer_min"], probepruefung.aufgaben(zeile)
    for i, x in enumerate(aufgaben, start=1):
        x |= {"titel": f"{i}. Aufgabe ({x['punkte']} Punkte)", "zeit": f"≈ {round(x['punkte'] * dauer / 100)} min",
              "herkunft": f"{x['art'].gruppe} › {x['aufgabe'].titel}",
              "punkte_satz": f"{komma(x['erreicht'])} / {x['punkte']}" if fertig else f"{x['punkte']} Punkte",
              "weg_offen": fertig and x["erreicht"] < x["punkte"]}  # volle Punkte: der Lösungsweg bleibt zugeklappt
    werte = {"zeile": zeile, "aufgaben": aufgaben, "fertig": fertig, "rest": max(0, rest), "umfang_text": umfang_name(zeile["pfad"]),
             "daten": f"{len(aufgaben)} Aufgaben · {dauer} Minuten Prüfungszeit · {sum(x['punkte'] for x in aufgaben)} Punkte",
             "zeitplan": "Lies jede Aufgabe ganz, bevor du anfängst. Plane etwa " + f"{dauer / 100:.1f}".replace(".", ",") + " Minuten je Punkt."}
    if fertig:
        gebraucht = min(gebraucht or 0, dauer * 60)
        werte |= {"bestanden": zeile["punkte"] >= simulation.BESTANDEN_AB,
                  "punkte_satz": Markup("%s von 100 Punkten") % zahl(komma(zeile["punkte"])), "note_satz": note_satz(zeile["note"]),
                  "hinweis": f"{NOTENSCHLUESSEL} · {gebraucht // 60}:{gebraucht % 60:02d} min von {dauer} gebraucht"}
    return werte


def probe_sichern(con, zeile, wert) -> str:
    """Zwischenspeichern, solange nicht abgegeben ist; zurück kommt der Satz für die Leiste über dem Heft."""
    if zeile["beendet_am"]:
        return "Schon abgegeben"
    probepruefung.speichern(con, zeile["id"], probe_eingaben(zeile, wert))
    return f"Gespeichert um {datetime.now():%H:%M}"


def probe_einreichen(con, zeile, wert) -> None:
    """Abgabe oder Zeit um: die letzten Antworten speichern, dann einmal auswerten. Schon abgegeben: nichts ändert sich."""
    if not zeile["beendet_am"]:  # neu laden nach der Abgabe zeigt nur die Auswertung
        probepruefung.speichern(con, zeile["id"], probe_eingaben(zeile, wert))
        probepruefung.auswerten(con, zeile["id"])


@bp.get("/probe")
def probe():
    """Startseite: wie die Prüfung aufgebaut ist, die laufende und der Verlauf mit Punkten und Note."""
    return render_template("rechnen/probe.html", aufgaben=None, **probe_start(db()))


@bp.post("/probe/neu")
def probe_neu():
    return redirect(url_for("rechnen.probe_heft", pp_id=probe_beginnen(db())))


@bp.get("/probe/<int:pp_id>")
def probe_heft(pp_id):
    """Das Heft mit Restzeit; nach der Abgabe dasselbe Heft mit Punkten je Aufgabe, Note und Lösungswegen."""
    con = db()
    return render_template("rechnen/probe.html", **probe_heft_werte(con, probe_oder_404(con, pp_id)))


@bp.post("/probe/<int:pp_id>/speichern")
def probe_speichern(pp_id):
    con = db()
    return probe_sichern(con, probe_oder_404(con, pp_id), _formular)


@bp.post("/probe/<int:pp_id>/abgeben")
def probe_abgeben(pp_id):
    """Abgabe oder Zeit um: die letzten Antworten speichern, dann einmal auswerten."""
    con = db()
    probe_einreichen(con, probe_oder_404(con, pp_id), _formular)
    return redirect(url_for("rechnen.probe_heft", pp_id=pp_id))


@bp.get("/<art>")
def aufgabe(art):
    art_oder_404(art)
    gemischt = request.args.get("gemischt") == "1"
    seed = request.args.get("seed", type=int)
    if seed is None:  # jede Aufgabe hat eine feste Adresse: derselbe Seed, dieselbe Aufgabe
        return redirect(url_for("rechnen.aufgabe", art=art, seed=random.randrange(SEEDS), gemischt=1 if gemischt else None))
    antwort = make_response(seite_oder_fragment("rechnen/aufgabe.html", "rechnen/_karte.html", **_kontext(art, seed, gemischt)))
    if ist_fragment():  # „Nächste Aufgabe“ tauscht nur die Karte, die Adresse zieht mit
        antwort.headers["HX-Push-Url"] = url_for("rechnen.aufgabe", art=art, seed=seed, gemischt=1 if gemischt else None)
    return antwort


def eingaben_lesen(aufgabe: rechnen.Aufgabe, wert) -> dict[str, str]:
    """Je Feld die Eingabe aus wert(Feldname), gekürzt: SQL und Pseudocode so lang wie die Sandbox erlaubt, sonst 200 Zeichen."""
    return {f.name: str(wert(f.name) or "")[:sql.ZEICHEN if f.typ in ("sql", "code") else 200] for f in aufgabe.felder}


def versuch(con, aufgabe: rechnen.Aufgabe, seed: int, eingaben: dict[str, str], aufgegeben: bool, start: int | None) -> dict:
    """Prüft alle Felder und speichert den Versuch: {werte, vergleich}. Ohne Bewertung, nichts gespeichert: {leer} (nichts
    eingetragen) oder {sql_fehler} bzw. {code_fehler} mit der Meldung."""
    if not aufgegeben and not any(e.strip() for e in eingaben.values()):  # ↵ zu früh oder doppelt: nichts speichern
        return {"leer": True}
    vergleich = None
    if aufgabe.sandbox:  # SQL: was abweicht; beim Aufgeben das Ergebnis der Musterlösung
        feld = aufgabe.felder[0]
        if aufgegeben:
            vergleich = {"muster": sql.ausfuehren(*aufgabe.sandbox, feld.loesung)["tabellen"]}
        elif "fehler" in (vergleich := rechnen.sql_vergleich(aufgabe, eingaben[feld.name])):
            return {"sql_fehler": vergleich["fehler"]}  # läuft nicht: die Anweisung bleibt zum Korrigieren stehen
    elif aufgabe.testfaelle and not aufgegeben:  # Pseudocode: je Testfall erwartet und erhalten
        if "fehler" in (vergleich := rechnen.code_vergleich(aufgabe, eingaben[aufgabe.felder[0].name])):
            return {"code_fehler": vergleich["fehler"]}  # lässt sich nicht lesen: wie bei SQL
    # SQL und Pseudocode haben ein Feld und sind schon verglichen: nicht noch einmal ausführen
    werte = ({aufgabe.felder[0].name: vergleich["ergebnis"] == 3} if vergleich and "ergebnis" in vergleich
             else rechnen.pruefen(aufgabe, eingaben))
    dauer = min(max(int(time.time()) - start, 0), 3600) if start else None
    con.execute("INSERT INTO rechenuebung (art, seed, richtig, felder_richtig, felder_gesamt, dauer_s) VALUES (?, ?, ?, ?, ?, ?)",
                (aufgabe.art, seed, int(not aufgegeben and all(werte.values())), sum(werte.values()), len(werte), dauer))
    con.commit()
    return {"werte": werte, "vergleich": vergleich}


def keine_bewertung(ergebnis: dict) -> str:
    """Der Satz zu einem Versuch ohne Bewertung (versuch: leer, sql_fehler oder code_fehler), ohne Schlusspunkt."""
    grund, meldung = next(iter(ergebnis.items()))
    return KEINE_BEWERTUNG[grund].format(meldung)


def urteil(werte: dict[str, bool], vergleich: dict | None, aufgegeben: bool) -> dict:
    """Stufe (3 richtig, 2 teilweise, 1 falsch, 0 aufgegeben), der Satz dazu und beim Aufgeben ein Hinweis."""
    n, faelle = sum(werte.values()), (vergleich or {}).get("faelle") or []
    if aufgegeben:
        stufe, satz = 0, "Hier ist der Rechenweg."
    elif n == len(werte):
        stufe, satz = 3, "Richtig."
    elif faelle:  # Pseudocode: Teilpunkte nach Testfällen (Stufe 2, wenn einige bestehen), wie die Stufen bei SQL
        stufe, satz = vergleich["ergebnis"], f"{sum(bool(f['ok']) for f in faelle)} von {len(faelle)} Testfällen bestanden."
    elif n:
        stufe, satz = 2, f"{n} von {len(werte)} richtig."
    elif vergleich and vergleich.get("ergebnis") == 2:
        # SQL knapp daneben (richtige Zeilen, falsche Reihenfolge o. ä.): zählt nicht als gelöst, heißt aber nicht „falsch“
        stufe, satz = 2, "Fast richtig."
    else:
        stufe, satz = 1, "Leider falsch."
    return {"stufe": stufe, "satz": satz, "hinweis": "Zählt als nicht gelöst. Rechne die nächste selbst." if aufgegeben else None}


def auswertung(vergleich: dict | None, werte: dict[str, bool]) -> Markup:
    """SQL und Pseudocode nach dem Prüfen als HTML: was abweicht und beide Ergebnisse, aufgegeben das der Musterlösung;
    je Testfall erwartet und erhalten. Leer, wenn es nichts zu zeigen gibt."""
    if not vergleich:
        return Markup("")
    return Markup(render_template("rechnen/_auswertung.html", vergleich=vergleich, offen=not all(werte.values())).strip())


@bp.post("/<art>/pruefen")
def pruefen(art):
    """Prüft alle Felder und speichert den Versuch; „Rechenweg zeigen“ (aufgeben=1) zählt als nicht gelöst."""
    art_oder_404(art)
    seed = request.form.get("seed", type=int)
    if seed is None:
        abort(400)
    aufgabe = rechnen.erzeugen(art, seed)
    eingaben = eingaben_lesen(aufgabe, lambda name: request.form.get(f"feld-{name}"))
    aufgegeben = request.form.get("aufgeben") == "1"
    gemischt = request.form.get("gemischt") == "1"
    start = request.form.get("start", type=int)
    ergebnis = versuch(db(), aufgabe, seed, eingaben, aufgegeben, start)
    if "werte" not in ergebnis:  # keine Bewertung: die Karte bleibt offen, mit dem Hinweis
        return render_template("rechnen/_karte.html", **_kontext(art, seed, gemischt, None if "leer" in ergebnis else eingaben)
                               | {"start": start or int(time.time())} | ergebnis, keine_bewertung=keine_bewertung(ergebnis))
    werte, vergleich = ergebnis["werte"], ergebnis["vergleich"]
    return render_template("rechnen/_karte.html", **_kontext(art, seed, gemischt, eingaben, werte, aufgegeben),
                           urteil=urteil(werte, vergleich, aufgegeben), auswertung=auswertung(vergleich, werte))


def _aufgabe_mit_oder_404(art: str, seed: int | None, merkmal: str) -> rechnen.Aufgabe:
    """Die Aufgabe, wenn sie das Merkmal hat (sandbox: SQL, testfaelle: Pseudocode)."""
    art_oder_404(art)
    if seed is None:
        abort(400)
    aufgabe = rechnen.erzeugen(art, seed)
    return aufgabe if getattr(aufgabe, merkmal) else abort(404)


@bp.post("/<art>/sql")
def sql_ausfuehren(art):
    """SQL-Aufgabe: die eigene Anweisung in der Sandbox ausführen, wie in Üben (Ergebnis oder die Meldung von SQLite)."""
    aufgabe = _aufgabe_mit_oder_404(art, request.form.get("seed", type=int), "sandbox")
    return sql_lauf(aufgabe, request.form.get(request.form.get("praefix", "feld-") + aufgabe.felder[0].name, ""))


def sql_lauf(aufgabe: rechnen.Aufgabe, eigene: str) -> str:
    try:
        return render_template("keiko/_sql.html", **sql.ausfuehren(*aufgabe.sandbox, eigene))
    except sql.SqlFehler as fehler:
        return render_template("keiko/_sql.html", fehler=str(fehler))


def sql_daten(aufgabe: rechnen.Aufgabe) -> str:
    return render_template("keiko/_sql.html", meldung="Beispieldaten", tabellen=sql.tabellen(*aufgabe.sandbox))


@bp.get("/<art>/tabellen")
def sql_tabellen(art):
    """Die erfundenen Beispieldaten einer SQL-Aufgabe."""
    return sql_daten(_aufgabe_mit_oder_404(art, request.args.get("seed", type=int), "sandbox"))


@bp.post("/<art>/code")
def code_ausfuehren(art):
    """Pseudocode-Aufgabe: den eigenen Code mit dem Beispiel der Frage ausführen (Ausgabe oder die Meldung mit Zeilennummer)."""
    aufgabe = _aufgabe_mit_oder_404(art, request.form.get("seed", type=int), "testfaelle")
    return code_lauf(aufgabe, request.form.get(request.form.get("praefix", "feld-") + aufgabe.felder[0].name, ""))


def code_lauf(aufgabe: rechnen.Aufgabe, eigene: str) -> str:
    faelle, ziel = aufgabe.testfaelle
    return render_template("rechnen/_code.html", **pseudocode.ausprobieren(eigene[:sql.ZEICHEN], faelle[0], ziel))
