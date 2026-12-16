"""Heute und Fahrplan für die App: dieselben Werte wie die Seiten (routen/heute.py), die Sätze fertig formuliert."""

from flask import Blueprint, abort, request, url_for

from saku.lernen import fahrplan, tagesziel
from saku.web import db
from saku.web.routen import heute as seite

bp = Blueprint("heute", __name__)

TAGE = "MDMDFSS"  # Wochentage als Buchstabe, Montag zuerst


def _n(n: int, eins: str, viele: str) -> str:
    return f"{n} {eins if n == 1 else viele}"


def _teil(con) -> str:
    return con.execute("SELECT teil FROM v_umfang").fetchone()[0]


def _ueben(thema_id: int) -> str:
    return url_for("keiko.index", thema=thema_id)


def _rueckblick(w: dict | None) -> dict | None:
    """Wochenrückblick wie heute/_woche.html."""
    if not w:
        return None
    pfeil = "↑" if w["n"] > w["davor"] else "↓" if w["n"] < w["davor"] else "="
    zahlen = [{"zahl": str(w["n"]), "text": "Bewertung" if w["n"] == 1 else "Bewertungen", "zusatz": f"{pfeil} Vorwoche {w['davor']}"},
              {"zahl": str(w["sicher"]), "text": "sicher geworden", "zusatz": None},
              {"zahl": f"{round(100 * w['quote'])} %", "text": "gewusst", "zusatz": None}]
    gerechnet, richtig = w["rechnen"]
    if gerechnet:
        zahlen.append({"zahl": str(gerechnet), "text": "gerechnet", "zusatz": f"{round(100 * richtig / gerechnet)} % richtig"})
    thema = lambda t: t and {"name": t["name"], "text": f"{round(100 * t['quote'])} % gewusst", "pfad": _ueben(t["id"])}
    return {"zahlen": zahlen, "staerkstes": thema(w["staerkstes"]), "schwaechstes": thema(w["schwaechstes"])}


def _heute(con) -> dict:
    """Die Seite Heute (heute/index.html) als Daten; ohne „Neu in Saku“ und den Lernkalender der 20 Wochen."""
    u = seite.uebersicht(con)
    ziel, tage, teil, station = u["ziel"], u["tage"], _teil(con), u["station"]
    if ziel["erreicht"]:
        satz = "Für heute ist alles geschafft."
    else:
        satz = _n(ziel["neu_offen"], "neue Teilaufgabe", "neue Teilaufgaben") + (
            f" und {_n(ziel['wdh_offen'], 'Wiederholung', 'Wiederholungen')}" if ziel["wdh_offen"] else "") + f", etwa {u['minuten']} Minuten."
    knoepfe = [{"titel": f"{titel} · {n}", "pfad": pfad} for titel, n, pfad in (
        ("Fehlerkorb", u["rot"], url_for("keiko.index", modus="fehler")),
        ("Grundwissen", u["grundwissen"]["faellig"], url_for("keiko.grundwissen"))) if n]
    if tage is None:
        termin_text = f"Wann ist deine {teil}?"
    elif tage >= 0:
        termin_text = f"{'Tag' if tage == 1 else 'Tage'} bis zur {teil}"
    else:
        termin_text = "Der Termin liegt hinter dir."
    gerechnet, richtig = u["gerechnet"]
    if u["rechnen_ziel"]:
        rechnen = {"text": f"Rechnen {gerechnet} / {u['rechnen_ziel']}", "pfad": url_for("rechnen.gemischt")}
    elif gerechnet:
        rechnen = {"text": f"Heute gerechnet: {gerechnet} · {round(100 * richtig / gerechnet)} %", "pfad": url_for("rechnen.index")}
    else:
        rechnen = None
    if u["mankai"]:
        reife_satz = "Volle Blüte, prüfungsreif."
    elif u["prozent"] >= 80:
        reife_satz = "Fast da: noch zwei bestandene Simulationen in Folge."
    elif u["prozent"] > 0:
        reife_satz = "Anteil der Prüfungspunkte, die bei dir sitzen."
    else:
        reife_satz = "Zählt die Punkte, die bei dir sicher sitzen."
    von = max(station["position"] - 2, 0) if station else 0
    return {
        "leer": not con.execute("SELECT 1 FROM teilaufgabe LIMIT 1").fetchone(),
        "gruss": u["gruss"][1],
        "gruss_japanisch": u["gruss"][0],
        "datum": u["datum"],
        "satz": satz,
        "weiter": {"titel": "Weiter üben", "pfad": url_for("keiko.index", extra=1)} if ziel["erreicht"]
        else {"titel": "Los geht’s", "pfad": url_for("keiko.index")},
        "knoepfe": knoepfe,
        "termin": {"tage": tage, "text": termin_text, "datum": u["termin_lang"] or None,
                   "vorschlaege": tagesziel.ihk_termine(teil) if tage is None else []},
        "ziel": ziel | {"fehlerkorb": u["rot"], "minuten": u["minuten"]},
        "rechnen": rechnen and rechnen | {"gerechnet": gerechnet, "ziel": u["rechnen_ziel"]},
        "reife": {"prozent": u["prozent"], "mankai": u["mankai"], "satz": reife_satz}
        | {status: u["reife"][status] or 0 for status in ("gruen", "gelb", "rot", "neu")},
        "station": station and {
            "position": station["position"], "anzahl": len(u["stationen"]), "titel": station["titel"],
            "text": f"{station['sicher']} von {station['gesamt']} Teilaufgaben sicher",
            "pfad": url_for("michi.station", station_id=station["id"]),
            "steine": ["fertig" if s["bestanden"] else "aktuell" if s["aktuell"] else "offen" for s in u["stationen"][von:von + 7]]},
        "lernserie": {"tage": u["lernserie"], "text": f"{_n(u['lernserie'], 'Tag', 'Tage')} in Folge", "woche": [
            {"buchstabe": TAGE[t["tag"].weekday()], "uebungen": t["n"], "text": f"{t['tag']:%d.%m.}: {_n(t['n'], 'Übung', 'Übungen')}"}
            for t in u["woche"]]},
        "themen": [{"name": t["name"], "punkte": t["punkte_gesamt"], "gruen": t["punkte_gruen"], "gelb": t["punkte_gelb"],
                    "rot": t["punkte_rot"], "pfad": _ueben(t["thema_id"])} for t in u["themen"]],
        "luecken": [{"operator": l["operator"], "thema": l["name"], "anzahl": l["n"], "beispiel": l["beispiel"],
                     "pfad": _ueben(l["thema_id"])} for l in u["luecken"]],
        "rueckblick": _rueckblick(u["rueckblick"]),
        "simulation": u["laufend"] and url_for("shiken.simulation", sim_id=u["laufend"]["id"]),
    }


@bp.get("/heute")
def heute():
    return _heute(db())


@bp.post("/heute/termin")
def termin():
    """Prüfungstermin des gewählten Teils eintragen, {"datum": "JJJJ-MM-TT"}; zurück kommt Heute mit dem neuen Tagesziel."""
    con = db()
    rumpf = request.get_json(silent=True)
    try:
        seite.termin_setzen(con, str(rumpf.get("datum", "")).strip() if isinstance(rumpf, dict) else "")
    except ValueError:
        abort(400, "Das ist kein gültiges Datum.")
    return _heute(con)


def _tempo(t: dict) -> dict:
    """Tempo und Prognose in Sätzen. Dieselben Fälle formuliert noch einmal heute/fahrplan.html; test_api_heute hält beide gleich."""
    schnitt = "" if t["schnitt"] is None else f"{round(t['schnitt'], 1):g}".replace(".", ",")
    bis = f" Mit {t['noetig']} am Tag schaffst du es bis {t['letzter']:%d.%m.%Y}." if t["termin"] else ""
    satz = None
    if not t["rest"]:
        titel, klein = "Alles einmal gesehen.", "Jede Teilaufgabe im Umfang hast du schon geübt. Jetzt zählen die Wiederholungen."
    elif t["schnitt"] is None:
        titel = "Noch kein Tempo."
        klein = f"Nach deinem ersten Lerntag rechnet Saku hier hoch, wann du alle {t['rest']} neuen Teilaufgaben gesehen hast." + (
            f" Für deinen Termin reichen {t['noetig']} am Tag." if t["termin"] else "")
    else:
        titel = f"{schnitt} neue am Tag"
        if not t["fertig"]:
            satz = "In deinen letzten Lerntagen kamen keine neuen dazu." + bis
        else:
            satz = f"Bei {schnitt} neuen am Tag bist du am {t['fertig']:%d.%m.%Y} durch"
            if t["termin"]:
                abstand = t["abstand"]
                satz += " – " + (f"{_n(abstand, 'Tag', 'Tage')} vor der Prüfung" if abstand > 0
                                 else f"{_n(-abstand, 'Tag', 'Tage')} nach der Prüfung" if abstand < 0 else "am Tag der Prüfung") + "."
                satz += bis if t["fertig"] > t["letzter"] else " Danach bleibt Zeit für Wiederholungen und Simulationen."
            else:
                satz += "."
        klein = f"Schnitt der letzten {_n(t['lerntage'], 'Lerntag', 'Lerntage')} · noch {t['rest']} neue" + (
            f" · letzter Lerntag vor dem Puffer {t['letzter']:%d.%m.}" if t["termin"] else "")
    return {"titel": titel, "satz": satz, "klein": klein,
            "hinweis": None if t["termin"] else "Trag deinen Prüfungstermin ein, dann vergleicht Saku dein Tempo mit dem Termin."}


def _anteile(a: dict) -> dict:
    return {"sicher": a["sicher"], "aufbau": a["aufbau"], "nie": a["nie"], "text": f"{round(a['sicher'])} % sicher · {round(a['punkte'])} P."}


@bp.get("/fahrplan")
def fahrplan_bis_zur_pruefung():
    """Die Seite Fahrplan (heute/fahrplan.html) als Daten, ?tage=30 für die längere Prognose; statt der Kalenderdatei die
    Meilensteine als Liste."""
    con = db()
    w = seite.fahrplan_werte(con, 30 if request.args.get("tage") == "30" else 14)
    tage, gesamt = w["tage"], w["abdeckung"]["gesamt"]
    kennzahlen = [] if tage is None or tage < 0 else [
        {"etikett": "Bis zur Prüfung", "zahl": str(tage), "text": "Tag" if tage == 1 else "Tage"},
        {"etikett": "Lerntage", "zahl": str(w["lerntage"]), "text": f"nach {w['puffer']} Tagen Puffer"},
        {"etikett": "Tempo heute", "zahl": str(w["ziel"]["neu"]), "text": "neue laut Tagesziel"}]
    return {
        "titel": f"Bis zur {_teil(con)}",
        "kennzahlen": kennzahlen,
        "hinweis": None if kennzahlen else "Noch kein Prüfungstermin." if tage is None else "Der Termin liegt hinter dir.",
        "spanne": w["spanne"],
        "prognose": [{
            "tag": t["tag"].isoformat(), "buchstabe": TAGE[t["tag"].weekday()], "nummer": t["tag"].day,
            "wdh": t["wdh"], "neu": t["neu"], "heute": t["heute"], "pruefung": t["pruefung"],
            "text": ("Heute, " if t["heute"] else "") + f"{t['tag']:%d.%m.}: {_n(t['wdh'], 'Wiederholung', 'Wiederholungen')}, {t['neu']} neue"
                    + (", Prüfung" if t["pruefung"] else "")} for t in w["prognose"]],
        "tempo": _tempo(w["tempo"]),
        "abdeckung": _anteile(gesamt) | {
            "satz": f"{round(gesamt['sicher'])} % der Prüfungspunkte sitzen sicher" + (
                f", {round(gesamt['aufbau'])} % sind im Aufbau" if gesamt["aufbau"] >= 0.5 else "") + ".",
            "bereiche": [_anteile(b) | {"name": b["name"], "themen": [
                _anteile(th) | {"name": th["name"], "pfad": _ueben(th["id"])} for th in b["themen"]]} for b in w["abdeckung"]["bereiche"]]},
        "gewinn": [{
            "name": th["name"], "punkte": f"+{round(th['gewinn'])} P.", "pfad": _ueben(th["thema_id"]),
            "text": f"{_n(th['teilaufgaben'], 'Teilaufgabe', 'Teilaufgaben')} · zuletzt {w['termin_name'](th['letzter_termin'])}"
                    f" · {round(100 * th['beherrschung'])} % Lernstand"} for th in w["gewinn"]],
        "meilensteine": [{"uid": m["uid"], "datum": f"{m['tag']:%d.%m.%Y}", "titel": m["titel"].removeprefix("Saku: "), "text": m["text"]}
                         for m in fahrplan.meilensteine(con)],
    }
